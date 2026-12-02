final Set<void Function()> _onVisible = <void Function()>{};

void installAppUpdateVisibilityListener(void Function() onVisible) {
  _onVisible.add(onVisible);
}

void uninstallAppUpdateVisibilityListener([void Function()? onVisible]) {
  if (onVisible != null) {
    _onVisible.remove(onVisible);
  } else {
    _onVisible.clear();
  }
}
