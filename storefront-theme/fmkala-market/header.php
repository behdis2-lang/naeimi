<!doctype html>
<html <?php language_attributes(); ?>>
<head>
<meta charset="<?php bloginfo('charset'); ?>">
<meta name="viewport" content="width=device-width, initial-scale=1">
<?php wp_head(); ?>
</head>
<body <?php body_class(); ?>>
<?php wp_body_open(); ?>
<div class="top-note">خرید آسان، پرداخت امن و ارسال به سراسر ایران</div>
<header class="site-header">
  <div class="site-shell">
    <div class="header-row">
      <a class="brand" href="<?php echo esc_url(home_url('/')); ?>" aria-label="<?php esc_attr_e('صفحه اصلی', 'fmkala-market'); ?>">
        <?php if (has_custom_logo()) { the_custom_logo(); } else { echo esc_html(get_bloginfo('name') ?: 'FMKALA MARKET'); } ?>
        <small>ONLINE MARKETPLACE</small>
      </a>
      <form class="search-form" role="search" method="get" action="<?php echo esc_url(home_url('/')); ?>">
        <input type="search" name="s" placeholder="دنبال چه محصولی می‌گردی؟" value="<?php echo esc_attr(get_search_query()); ?>">
        <?php if (class_exists('WooCommerce')) : ?><input type="hidden" name="post_type" value="product"><?php endif; ?>
        <button type="submit">جستجو</button>
      </form>
      <div class="header-actions">
        <?php if (class_exists('WooCommerce')) : ?>
          <a href="<?php echo esc_url(wc_get_page_permalink('myaccount')); ?>">حساب کاربری</a>
          <a href="<?php echo esc_url(wc_get_cart_url()); ?>">سبد خرید (<?php echo esc_html(WC()->cart ? WC()->cart->get_cart_contents_count() : 0); ?>)</a>
        <?php else : ?><a href="#">حساب کاربری</a><a href="#">سبد خرید</a><?php endif; ?>
      </div>
    </div>
    <nav class="main-nav" aria-label="منوی اصلی">
      <?php wp_nav_menu(array('theme_location' => 'primary', 'container' => false, 'fallback_cb' => false)); ?>
    </nav>
  </div>
</header>
<main id="main-content" class="site-shell">
