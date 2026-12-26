/* call-id: 629996 */
/*
 * void ni_flattening(long n, const double *q, double *flat)
 *
 * q holds n+4 cells numbered -2..n+1, 7 doubles per cell:
 *   0: density, 1: x-velocity, 2: y-velocity, 3: z-velocity,
 *   4: pressure, 5: gamma, 6: internal energy per unit volume
 * cell i located at q + 7*(i+2)
 *
 * For i = 0..n-1:
 *   d1 = |p[i+1] - p[i-1]|
 *   d2 = |p[i+2] - p[i-2]|
 *   b = d1 / max(d2, 1e-99)
 *   z = d1 / (gamma[i]*p[i])
 *   a = clamp((0.85-b)/0.10, 0, 1)
 *   f = 1
 *   if u[i+1] < u[i]: f = max(a, clamp((0.75-z)/0.50, 0, 1))
 *   flat[i] = min(1, f)
 */

    .text
    .globl ni_flattening
    .type ni_flattening,@function

ni_flattening:
    testq   %rdi, %rdi
    jle     .Ldone

    /* rdi = n, rsi = q, rdx = flat */
    xorq    %rcx, %rcx              /* i = 0 */

    /* constants in xmm registers, reused each iteration */
    movsd   .Lc_tiny(%rip), %xmm8     /* 1e-99 */
    movsd   .Lc_zero(%rip), %xmm9      /* 0.0 */
    movsd   .Lc_one(%rip), %xmm10      /* 1.0 */
    movsd   .Lc_085(%rip), %xmm11      /* 0.85 */
    movsd   .Lc_inv010(%rip), %xmm12   /* 1/0.10 */
    movsd   .Lc_075(%rip), %xmm13      /* 0.75 */
    movsd   .Lc_inv050(%rip), %xmm14   /* 1/0.50 */

.Lloop:
    /* base pointer for cell i: rsi + 7*8*(i+2) = rsi + 56*(i+2) */
    movq    %rcx, %rax
    addq    $2, %rax
    imulq   $56, %rax, %rax
    leaq    (%rsi, %rax), %r8        /* r8 = &q[cell i] */

    /* pointers for i-2, i-1, i+1, i+2 relative to r8 (each cell 56 bytes) */
    /* pressure offset = 4*8 = 32; x-velocity offset = 1*8=8; gamma offset=5*8=40 */

    movsd   32(%r8), %xmm0            /* p[i] */
    movsd   40(%r8), %xmm1            /* gamma[i] */

    movsd   -56+32(%r8), %xmm2        /* p[i-1] */
    movsd   56+32(%r8), %xmm3         /* p[i+1] */
    movsd   -112+32(%r8), %xmm4       /* p[i-2] */
    movsd   112+32(%r8), %xmm5        /* p[i+2] */

    /* d1 = |p[i+1]-p[i-1]| */
    subsd   %xmm2, %xmm3
    andpd   .Labsmask(%rip), %xmm3    /* xmm3 = d1 */

    /* d2 = |p[i+2]-p[i-2]| */
    subsd   %xmm4, %xmm5
    andpd   .Labsmask(%rip), %xmm5    /* xmm5 = d2 */

    /* max(d2, 1e-99) */
    maxsd   %xmm8, %xmm5              /* xmm5 = max(d2,tiny) */

    /* b = d1 / max(d2,tiny) */
    movapd  %xmm3, %xmm6
    divsd   %xmm5, %xmm6              /* xmm6 = b */

    /* z = d1 / (gamma[i]*p[i]) */
    mulsd   %xmm0, %xmm1               /* xmm1 = gamma[i]*p[i] */
    movapd  %xmm3, %xmm7
    divsd   %xmm1, %xmm7               /* xmm7 = z */

    /* a = clamp((0.85-b)/0.10, 0,1) */
    movapd  %xmm11, %xmm0
    subsd   %xmm6, %xmm0                /* 0.85 - b */
    mulsd   %xmm12, %xmm0               /* * (1/0.10) */
    minsd   %xmm10, %xmm0
    maxsd   %xmm9, %xmm0                 /* xmm0 = a */

    /* f = 1 initially */
    movapd  %xmm10, %xmm1               /* xmm1 = f */

    /* load u[i], u[i+1] */
    movsd   8(%r8), %xmm2                /* u[i] */
    movsd   56+8(%r8), %xmm3             /* u[i+1] */

    comisd  %xmm2, %xmm3                 /* compare u[i+1] (xmm3) vs u[i] (xmm2) */
    jae     .Lskip_f                     /* if u[i+1] >= u[i], keep f=1 */

    /* compute g = clamp((0.75-z)/0.50, 0,1) */
    movapd  %xmm13, %xmm4
    subsd   %xmm7, %xmm4                 /* 0.75 - z */
    mulsd   %xmm14, %xmm4                /* * (1/0.50) */
    minsd   %xmm10, %xmm4
    maxsd   %xmm9, %xmm4                  /* xmm4 = g */

    /* f = max(a, g) */
    movapd  %xmm0, %xmm1
    maxsd   %xmm4, %xmm1

.Lskip_f:
    /* flat[i] = min(1, f) */
    minsd   %xmm10, %xmm1
    movsd   %xmm1, (%rdx, %rcx, 8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop

.Ldone:
    ret

    .size ni_flattening, .-ni_flattening

    .section .rodata
    .align 16
.Labsmask:
    .quad 0x7fffffffffffffff
    .quad 0x7fffffffffffffff

    .align 8
.Lc_tiny:
    .double 1e-99
.Lc_zero:
    .double 0.0
.Lc_one:
    .double 1.0
.Lc_085:
    .double 0.85
.Lc_inv010:
    .double 10.0        /* 1/0.10 */
.Lc_075:
    .double 0.75
.Lc_inv050:
    .double 2.0          /* 1/0.50 */
