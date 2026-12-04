# Contains some of the less straightforward steps during Pop!_Os installation
## Setting up an encrypted drive when managing partitions manually via 'Advanced Installation'
During automated installation, the option to encrypt a hard drive is automatically available through a simple tick box. However, if one wants to have better control of the partitions (e.g., for dual-boot systems), then it is necessary to set such encryption up manually ... (even tho the tools to do so are clearly already available so it is a bit silly that there is no guide/helper)

### Partitions
For completeness' sake, I list the drive partitioning I like to use (as of 2026, assuming 1 TB drive, 32 GB RAM).

| Mount | Size | Format | Encrypted? |
| --------------- | --------------- | --------------- | --------------- |
| `/boot/efi`     | 2 GB            | fat32           | no              |
| `/recovery`     | 4 GB            | fat32           | no              |
| `/root`         | 128 GB          | ext4            | yes             |
| `/home`         | 858 GB          | ext4            | yes             |
| `swap`          | 32 GB           | Linux swap      | no              |

### Encryption
In this section we describe how to encrypt the `/root` and `/home` partition during the Pop!_Os installation process. We shall use the LUKS format cryptsetup, as it is already available on the system during installation (at least for Pop!_Os 24.04 it is). 
*Note that this should be done after you have allocated the partitions but before you assigned them functionality via the GUI.*

Here goes:
- Create the LUKS containers:
```bash
sudo cryptsetup luksFormat /dev/nvme0n1p<ROOT>
sudo cryptsetup luksFormat /dev/nvme0n1p<HOME>
sudo cryptsetup open /dev/nvme0n1p<ROOT> root
sudo cryptsetup open /dev/nvme0n1p<HOME> home

sudo mkfs.ext4 /dev/mapper/root
sudo mkfs.ext4 /dev/mapper/home
```
You should have `/dev/mapper/root` and `/dev/mapper/home` at this point

- Go to GUI and assign each partition its corresponding function. You will need to unlock the encrypted partitions before you can assign them and during this process it will ask for a name -- make sure to select a good one (i.e., "root" / "home"), it is non-trivial to change it afterwards. Continue to the next installation step but do **not** restart the system yet.

- At this point, the installer has written `/etc/fstab` with inner file-system but no crypttab entries for the encrypted containers. Thus, we need to do this ourselves and "bake it" into initramfs. First, confirm the containers are still open (they should be):
```bash
sudo -i
lsblk -o NAME,SIZE,FSTYPE,MOUNTPOINTS
```
and if not, open them again:
```bash
mkdir -p /mnt
mount /dev/mapper/<root-device> /mnt
ls /mnt/etc/fstab
```

- Next, we write the LUKS UUIDs to `/etc/crypttab`. First, get the UUIDs from the partitions:
```bash
cryptsetup luksUUID /dev/nvme0n1p<ROOT>
cryptsetup luksUUID /dev/nvme0n1p<HOME>
```
make a backup (technically optional, but recommended):
```bash
cp /mnt/etc/crypttab /mnt/etc/crypttab.bak
```
and the following two lines at the end of the file (make sure there is an empty newline at the end of the file):
```
root  UUID=<luks-uuid-root>  none  luks,initramfs
home  UUID=<luks-uuid-home>  none  luks

```

- Next, we make sure that `/etc/fstab` is set up. It should be as follows:
  * `/boot/efi` has PARTUUID matching `lsblk` and umask=0077
  * `/recovery` has umask=0077,nofail
  * `/` has UUID from `blkid /dev/mapper/<root-device>`
  * `/home` has valid UUID, has nofail
  * leave the line for swap as is

- Next, we build initramfs. First, we go into chroot:
```bash
mount /dev/nvme0n1p<ESP> /mnt/boot/efi
for i in /dev /dev/pts /proc /sys /run; do mount -B $i /mnt$i; done
chroot /mnt
```
and once inside, execute:
```
dpkg -l cryptsetup-initramfs | tail -1  # must show 'ii'; else: apt install cryptsetup-initramfs
cat /etc/initramfs-tools/conf.d/resume  # if it names a zram/missing device: edit to RESUME=none
update-initramfs -c -k all 2>&1 | tee /tmp/build.log
exit
```
If done correctly, `grep -i cryptsetup /tmp/build.log` will print nothing (if it does, fix the error **before** rebooting).

- Next, patch the loader. First, get the root UUID `UUID=$(blkid -s UUID -o value /dev/mapper/<root-device>)` and check that the value is valid. Then, make sure the last line of `/mnt/boot/efi/loader/entries/Pop_OS-current.conf` reads "options root=UUID=<real-uuid> ro quiet loglevel=0 ..."

- Finally, reboot:
```bash
sudo umount /mnt/dev/pts /mnt/dev /mnt/proc /mnt/sys /mnt/run 2>/dev/null
sudo umount /mnt/boot/efi /mnt
sudo reboot

```
If things do not boot as expected than do something along the lines of retracing the above steps. To diagnose issues, you can try:
```bash
sudo kernelstub -p  # "Root FS UUID:" should not be empty
sudo update-initramfs -c -k all 2>&1 | tee /tmp/build2.log
grep -i cryptsetup /tmp/build2.log  # This should be empty
```
(running `sudo apt update && sudo apt full-upgrade`) sooner rather than later also won't hurt



*NOTE/TODO: According to the internet there should have been some extra steps required to avoid having to decrypt both partitions at boot. However, this just worked for me so I did not question it.*
