/* void ni_flattening(long n, const double *q, double *flat)
 *
 * q layout: cell i (i from -2 to n+1) has 7 doubles starting at
 *   q[7*(i+2)+0] = density
 *   q[7*(i+2)+1] = x-velocity
 *   q[7*(i+2)+2] = y-velocity
 *   q[7*(i+2)+3] = z-velocity
 *   q[7*(i+2)+4] = pressure
 *   q[7*(i+2)+5] = gamma
 *   q[7*(i+2)+6] = internal energy per unit volume
 *
 * flat[i] for i = 0 .. n-1
 */

        .text
        .globl ni_flattening
        .type ni_flattening,@function

ni_flattening:
        /* rdi = n, rsi = q, rdx = flat */
        testq   %rdi, %rdi
        jle     .Ldone

        movsd   .Lone(%rip), %xmm8        /* 1.0 */
        movsd   .Ltiny(%rip), %xmm9       /* 1e-99 */
        movsd   .Lc085(%rip), %xmm10      /* 0.85 */
        movsd   .Linv010(%rip), %xmm11    /* 1/0.10 = 10 */
        movsd   .Lc075(%rip), %xmm12      /* 0.75 */
        movsd   .Linv050(%rip), %xmm13    /* 1/0.50 = 2 */
        xorpd   %xmm14, %xmm14            /* 0.0 */

        xorq    %rcx, %rcx                /* i = 0 */

.Lloop:
        /* base index for cell i in q (in cells) is i+2 */
        leaq    2(%rcx), %rax             /* rax = i+2 */
        imulq   $7, %rax, %rax            /* rax = 7*(i+2) */
        /* address of cell i's first field */
        leaq    (%rsi,%rax,8), %r8        /* r8 = &q[7*(i+2)] -> cell i base */

        /* cell i-1 base: subtract 7 doubles (56 bytes) */
        leaq    -56(%r8), %r9             /* cell i-1 */
        /* cell i+1 base: add 56 bytes */
        leaq    56(%r8), %r10             /* cell i+1 */
        /* cell i-2 base */
        leaq    -112(%r8), %r11           /* cell i-2 */
        /* cell i+2 base */
        leaq    112(%r8), %rax            /* cell i+2 */

        /* pressure offset = 4 doubles = 32 bytes */
        movsd   32(%r10), %xmm0           /* p[i+1] */
        movsd   32(%r9), %xmm1            /* p[i-1] */
        subsd   %xmm1, %xmm0
        andpd   .Labsmask(%rip), %xmm0    /* d1 = |p[i+1]-p[i-1]| */

        movsd   32(%rax), %xmm2           /* p[i+2] */
        movsd   32(%r11), %xmm3           /* p[i-2] */
        subsd   %xmm3, %xmm2
        andpd   .Labsmask(%rip), %xmm2    /* d2 = |p[i+2]-p[i-2]| */

        maxsd   %xmm9, %xmm2              /* max(d2, 1e-99) */

        movapd  %xmm0, %xmm4
        divsd   %xmm2, %xmm4              /* b = d1 / max(d2,1e-99) */

        /* z = d1 / (gamma[i]*p[i]) */
        movsd   40(%r8), %xmm5            /* gamma[i] (offset 5 doubles = 40) */
        movsd   32(%r8), %xmm6            /* p[i] */
        mulsd   %xmm6, %xmm5              /* gamma[i]*p[i] */
        movapd  %xmm0, %xmm7
        divsd   %xmm5, %xmm7              /* z */

        /* a = max(0, min(1, (0.85-b)/0.10)) */
        movapd  %xmm10, %xmm1             /* 0.85 */
        subsd   %xmm4, %xmm1              /* 0.85 - b */
        mulsd   %xmm11, %xmm1             /* *10 */
        minsd   %xmm8, %xmm1              /* min(1, ...) */
        maxsd   %xmm14, %xmm1             /* a */

        /* default f = 1 */
        movapd  %xmm8, %xmm3              /* f = 1 */

        /* check u[i+1] < u[i]  (x-velocity offset = 1 double = 8 bytes) */
        movsd   8(%r10), %xmm0            /* u[i+1] */
        movsd   8(%r8), %xmm2             /* u[i] */
        comisd  %xmm2, %xmm0              /* compare u[i+1] vs u[i] */
        jae     .Lskip_f                  /* if u[i+1] >= u[i], keep f=1 */

        /* f = max(a, min(1, (0.75-z)/0.50)) */
        movapd  %xmm12, %xmm5             /* 0.75 */
        subsd   %xmm7, %xmm5              /* 0.75 - z */
        mulsd   %xmm13, %xmm5             /* *2 */
        minsd   %xmm8, %xmm5              /* min(1, ...) */
        maxsd   %xmm1, %xmm5              /* max(a, ...) */
        movapd  %xmm5, %xmm3              /* f = that value */

.Lskip_f:
        minsd   %xmm8, %xmm3              /* flat[i] = min(1, f) */
        movsd   %xmm3, (%rdx,%rcx,8)

        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

.Ldone:
        ret

        .size ni_flattening, .-ni_flattening

        .section .rodata
        .align 16
.Labsmask:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff

        .align 8
.Lone:
        .double 1.0
.Ltiny:
        .double 1e-99
.Lc085:
        .double 0.85
.Linv010:
        .double 10.0
.Lc075:
        .double 0.75
.Linv050:
        .double 2.0
