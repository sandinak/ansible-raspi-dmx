# ansible-raspi-dmx
Ansible Playbooks to build out Raspi config for DMX stuff

- requires sshpass to get to the raspi unless you preconfigure with an ssh key.

## Notes
- Right now this requires a Mac environment for the build tool.  

## Operation
1. Need a base installation of Python and virtualenv ( ''' brew install python pyenv-virtualenv ''' )
2. clone this repo into a directory ```git clone https://github.com/sandinak/ansible-raspi-dmx```
3. ```cd ansible-raspi-dmx```
4. Run ```. sourceme <inventory>``` (for example ```. sourceme show```). This
runs ```make``` to build the virtualenv the first time, activates it, points
```ANSIBLE_INVENTORY``` at ```inventory/global``` plus ```inventory/<inventory>```,
and sets up the vault password lookup through pass(1). With no argument it uses
the ```home``` inventory.
5. Edit ```inventory/<inventory>/<inventory>.yml``` to match your hosting setup
6. use ansible-playbook to configure your host(s)
```
# everything: base raspi config, step controllers and the followspot
ansible-playbook playbooks/build/all.yml

# or one piece at a time
ansible-playbook playbooks/build/raspi.yml
ansible-playbook playbooks/build/steps.yml
ansible-playbook playbooks/build/sceptre.yml
ansible-playbook playbooks/build/dmx_followspot.yml
```

## Checks
Every pull request runs ```ansible-playbook --syntax-check``` on all playbooks
against the ```home``` and ```show``` inventories (see
```.github/workflows/syntax-check.yml```). To run the same check locally:
```
ANSIBLE_INVENTORY=inventory/global,inventory/show \
  ansible-playbook --syntax-check playbooks/build/all.yml
```

## Configuration
This configuration is setup for our current tour.  I'll make a more generic 
version of this moving forward and gilt in the work needed.  For now, you 
will want to setup groups thus:

- dmx_controllers - put any hosts in ths group will be setup to use the 
  https://www.bitwizard.nl/shop/DMX-interface-for-Raspberry-pi. 
  
- steps are setup to use raspi -> fadecandy controllers, where each step is 4 U 
  big

