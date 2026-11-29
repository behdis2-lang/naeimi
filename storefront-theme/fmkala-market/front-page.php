<?php get_header(); ?>
<section class="hero">
  <div class="hero-copy">
    <span class="eyebrow">تجربه‌ای ساده‌تر از خرید آنلاین</span>
    <h1>هرآنچه نیاز داری،<br>در یک انتخاب هوشمند</h1>
    <p>محصولات متنوع را ببین، مقایسه کن و با خیال راحت انتخاب کن.</p>
    <?php if (class_exists('WooCommerce')) : ?>
      <a class="button-light" href="<?php echo esc_url(wc_get_page_permalink('shop')); ?>">مشاهده همه محصولات</a>
    <?php else : ?><a class="button-light" href="#categories">به‌زودی</a><?php endif; ?>
  </div>
</section>

<section class="section" id="categories">
  <div class="section-head"><div><h2>دسته‌بندی‌های فروشگاه</h2><p>دسته‌های موردنیازت را سریع پیدا کن</p></div></div>
  <div class="category-grid">
    <?php
    $categories = array(
      array('⌘','کالای دیجیتال'), array('⌂','خانه و آشپزخانه'),
      array('✦','زیبایی و سلامت'), array('▣','مد و پوشاک'),
      array('⚽','ورزش و سفر'), array('▤','ابزار و تجهیزات')
    );
    foreach ($categories as $cat) : ?>
      <a class="category-tile" href="<?php echo esc_url(class_exists('WooCommerce') ? wc_get_page_permalink('shop') : '#'); ?>">
        <span class="category-symbol"><?php echo esc_html($cat[0]); ?></span><strong><?php echo esc_html($cat[1]); ?></strong>
      </a>
    <?php endforeach; ?>
  </div>
</section>

<section class="section">
  <div class="section-head"><div><h2>پیشنهادهای فروشگاه</h2><p>محصولات منتخب و تازه‌رسیده</p></div>
  <?php if (class_exists('WooCommerce')) : ?><a href="<?php echo esc_url(wc_get_page_permalink('shop')); ?>">همه محصولات ←</a><?php endif; ?></div>
  <?php if (class_exists('WooCommerce') && function_exists('wc_get_products')) :
    $products = wc_get_products(array('status' => 'publish', 'limit' => 8, 'orderby' => 'date', 'order' => 'DESC'));
    if ($products) : ?>
      <div class="product-grid">
      <?php foreach ($products as $product) : ?>
        <a class="product-card" href="<?php echo esc_url(get_permalink($product->get_id())); ?>">
          <?php echo $product->get_image('woocommerce_thumbnail'); ?>
          <h3><?php echo esc_html($product->get_name()); ?></h3>
          <div class="price"><?php echo wp_kses_post($product->get_price_html()); ?></div>
        </a>
      <?php endforeach; ?>
      </div>
    <?php else : ?><div class="empty-products">هنوز محصولی ثبت نشده است. پس از افزودن کالاها، محصولات این بخش خودکار نمایش داده می‌شوند.</div><?php endif;
  else : ?><div class="empty-products">بخش محصولات پس از نصب WooCommerce و ثبت کالاها فعال می‌شود.</div><?php endif; ?>
</section>

<section class="section benefits">
  <div class="benefit"><strong>خرید مطمئن</strong><span>اطلاعات روشن محصول و شرایط خرید</span></div>
  <div class="benefit"><strong>پرداخت امن</strong><span>اتصال به درگاه‌های معتبر پس از پذیرندگی</span></div>
  <div class="benefit"><strong>پشتیبانی پاسخ‌گو</strong><span>مسیر مشخص برای پیگیری سفارش</span></div>
</section>
<?php get_footer(); ?>
