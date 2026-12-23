/*
 * spark_flattening - x86-64 (System V, AT&T syntax), SSE2
 *
 * void spark_flattening(long n, const double *q, double *flat);
 *     %rdi = n, %rsi = q, %rdx = flat
 *
 * q layout: cell i (i in [-3, n+2]) starts at q + 56*i + 168 bytes,
 *     +0 DENS, +8 VELX, +16 VELY, +24 VELZ, +32 PRES, +40 GAMC, +48 RHOE
 *
 * For the inner loop over ii in {i-1, i, i+1} we keep a pointer p to the
 * first double of cell ii, i.e. p = q + 56*ii + 168, and use:
 *
 *   Q(ii-2, PRES) = p - 80     Q(ii+2, PRES) = p + 144
 *   Q(ii-1, PRES) = p - 24     Q(ii+1, PRES) = p +  88
 *   Q(ii  , PRES) = p + 32     Q(ii  , GAMC) = p +  40
 *   Q(ii-1, VELX) = p - 48     Q(ii+1, VELX) = p +  64
 *
 * Constants (kept in callee-irrelevant, caller-saved XMM regs):
 *   %xmm8  = 2.0          (= 1/(0.75-0.25))
 *   %xmm10 = d = fl(0.85) - fl(0.75)   (built at run time, exactly as C folds)
 *   %xmm11 = 0.75
 *   %xmm12 = 1.0
 *   %xmm13 = 1e-99
 *   %xmm14 = 0x7fffffffffffffff  (absolute-value mask)
 *   %xmm15 = 0.85
 */

    .text
    .p2align 4
    .globl  spark_flattening
    .type   spark_flattening, @function

spark_flattening:
    /* rdi = n, rsi = q, rdx = flat */
    testq   %rdi, %rdi
    jle     .Lret

    /* ---- load constants ---- */
    movsd   .Labs(%rip), %xmm14
    movsd   .Ltiny(%rip), %xmm13
    movsd   .Lone(%rip), %xmm12
    movsd   .Lc085(%rip), %xmm15
    movsd   .Lc075(%rip), %xmm11
    movsd   .Ltwo(%rip), %xmm8
    /* d = fl(0.85 - 0.75), computed exactly like the C constant folding */
    movapd  %xmm15, %xmm10
    subsd   %xmm11, %xmm10

    leaq    112(%rsi), %r9      /* p for cell i-1 (i = 0)          */
    movq    %rdi, %rcx          /* outer loop counter              */

.Louter:
    movapd  %xmm12, %xmm0       /* m = 1.0                          */
    movq    %r9, %r11           /* p = &cell ii (starts at i-1)     */
    movl    $3, %r10d           /* three ii values: i-1, i, i+1     */

.Linner:
    /* dp = Q(ii+1,PRES) - Q(ii-1,PRES) */
    movsd   -24(%r11), %xmm1
    movsd    88(%r11), %xmm2
    subsd   %xmm1, %xmm2            /* dp  */

    /* dp2 = Q(ii+2,PRES) - Q(ii-2,PRES) */
    movsd   -80(%r11), %xmm1
    movsd   144(%r11), %xmm3
    subsd   %xmm1, %xmm3            /* dp2 */

    andpd   %xmm14, %xmm2           /* ad  = |dp|  */
    andpd   %xmm14, %xmm3           /* ad2 = |dp2| */

    /* beta = ad / (ad2 > 1e-99 ? ad2 : 1e-99) */
    maxsd   %xmm13, %xmm3
    movapd  %xmm2, %xmm5
    divsd   %xmm3, %xmm5            /* beta */

    /* f = (0.85 - beta) / (0.85 - 0.75) */
    movapd  %xmm15, %xmm6
    subsd   %xmm5, %xmm6            /* 0.85 - beta */
    divsd   %xmm10, %xmm6           /* f */

    /* f = min(f, 1.0); f = max(f, 0.0) */
    minsd   %xmm12, %xmm6
    pxor    %xmm7, %xmm7            /* +0.0 */
    maxsd   %xmm7, %xmm6

    /* z = ad / (Q(ii,GAMC) * Q(ii,PRES)) */
    movsd   40(%r11), %xmm1
    mulsd   32(%r11), %xmm1         /* gamma * pres */
    divsd   %xmm1, %xmm2            /* z */

    /* if (Q(ii+1,VELX) < Q(ii-1,VELX))   (NaN => false) */
    movsd   -48(%r11), %xmm1        /* b = Q(ii-1,VELX) */
    comisd  64(%r11), %xmm1         /* compare b vs a = Q(ii+1,VELX) */
    ja      .Lconv                  /* b > a  <=>  a < b             */
    movapd  %xmm12, %xmm6           /* else f = 1.0                  */
    jmp     .Lmin

.Lconv:
    /* fz = (0.75 - z) / (0.75 - 0.25); fz = min(fz, 1.0); f = max(f, fz) */
    movapd  %xmm11, %xmm7
    subsd   %xmm2, %xmm7            /* 0.75 - z        */
    mulsd   %xmm8, %xmm7            /* / 0.5  == * 2.0 */
    minsd   %xmm12, %xmm7
    maxsd   %xmm7, %xmm6

.Lmin:
    /* m = min(m, f) */
    minsd   %xmm6, %xmm0

    addq    $56, %r11               /* next ii */
    decl    %r10d
    jnz     .Linner

    movsd   %xmm0, (%rdx)           /* flat[i] = m  */
    addq    $8, %rdx
    addq    $56, %r9
    decq    %rcx
    jnz     .Louter

.Lret:
    ret
    .size   spark_flattening, .-spark_flattening

    .section .rodata
    .p2align 3
.Labs:  .quad   0x7fffffffffffffff
.Lone:  .double 1.0
.Lc075: .double 0.75
.Lc085: .double 0.85
.Ltwo:  .double 2.0
.Ltiny: .double 1e-99

    .section .note.GNU-stack,"",@progbits
