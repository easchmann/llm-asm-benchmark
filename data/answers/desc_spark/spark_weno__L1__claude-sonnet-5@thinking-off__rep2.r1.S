/* spark_weno.S
 * void spark_weno(long n, const double *q, const double *flat,
 *                  double smalldens, double smallpres,
 *                  double *qm, double *qp)
 *
 * SysV x86-64 ABI:
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 *   xmm0 = smalldens
 *   xmm1 = smallpres
 *   rcx = qm
 *   r8  = qp
 */

    .text
    .globl spark_weno
    .type spark_weno,@function

spark_weno:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $136, %rsp
    /*
       stack layout (relative to rsp):
       0   s0
       8   s1
       16  s2
       24  s3
       32  s4
       40  f
       48  smalldens
       56  smallpres
       64  w1r
       72  w2r
       80  w3r
       88  w1l
       96  w2l
       104 w3l
    */

    movsd   %xmm0, 48(%rsp)
    movsd   %xmm1, 56(%rsp)

    mov     %rdi, %rbx          /* n */
    mov     %rsi, %r12          /* q */
    mov     %rdx, %r13          /* flat */
    mov     %rcx, %r14          /* qm */
    mov     %r8,  %r15          /* qp */

    test    %rbx, %rbx
    jle     .Ldone

    xor     %rbp, %rbp          /* i = 0 */

.Lloop_i:
    movsd   (%r13, %rbp, 8), %xmm0
    movsd   %xmm0, 40(%rsp)      /* f */

    /* compute cell base pointers s0..s4 */
    mov     %rbp, %rax
    imul    $56, %rax, %rax
    lea     (%r12, %rax), %r9    /* s0 cell base = q + i*56 */
    lea     56(%r9), %r10        /* s1 cell base */
    lea     112(%r9), %r11       /* s2 cell base */
    lea     168(%r9), %rsi       /* s3 cell base */
    lea     224(%r9), %rdi       /* s4 cell base */

    mov     %rbp, %rdx
    imul    $56, %rdx, %rdx      /* output byte offset for this cell */

    lea     (%r15, %rdx), %r8    /* qp + offset  (cell base) */
    lea     (%r14, %rdx), %rdx   /* qm + offset  (cell base), rdx reused */

    xor     %rcx, %rcx           /* v */

.Lloop_v:
    movsd   (%r9,  %rcx, 8), %xmm0
    movsd   (%r10, %rcx, 8), %xmm1
    movsd   (%r11, %rcx, 8), %xmm2
    movsd   (%rsi, %rcx, 8), %xmm3
    movsd   (%rdi, %rcx, 8), %xmm4
    movsd   %xmm0, 0(%rsp)
    movsd   %xmm1, 8(%rsp)
    movsd   %xmm2, 16(%rsp)
    movsd   %xmm3, 24(%rsp)
    movsd   %xmm4, 32(%rsp)

    /* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    movsd   %xmm0, %xmm5
    subsd   %xmm1, %xmm5
    subsd   %xmm1, %xmm5
    addsd   %xmm2, %xmm5
    mulsd   %xmm5, %xmm5
    mulsd   .Lc13_12(%rip), %xmm5

    movsd   %xmm1, %xmm6
    mulsd   .Lc4(%rip), %xmm6
    movsd   %xmm0, %xmm7
    subsd   %xmm6, %xmm7
    movsd   %xmm2, %xmm6
    mulsd   .Lc3(%rip), %xmm6
    addsd   %xmm6, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .Lc1_4(%rip), %xmm7
    addsd   %xmm7, %xmm5            /* b1 -> xmm5 */

    /* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
    movsd   %xmm1, %xmm6
    subsd   %xmm2, %xmm6
    subsd   %xmm2, %xmm6
    addsd   %xmm3, %xmm6
    mulsd   %xmm6, %xmm6
    mulsd   .Lc13_12(%rip), %xmm6

    movsd   %xmm1, %xmm7
    subsd   %xmm3, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .Lc1_4(%rip), %xmm7
    addsd   %xmm7, %xmm6            /* b2 -> xmm6 */

    /* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    movsd   %xmm2, %xmm7
    subsd   %xmm3, %xmm7
    subsd   %xmm3, %xmm7
    addsd   %xmm4, %xmm7
    mulsd   %xmm7, %xmm7
    mulsd   .Lc13_12(%rip), %xmm7

    movsd   %xmm2, %xmm8
    mulsd   .Lc3(%rip), %xmm8
    movsd   %xmm3, %xmm9
    mulsd   .Lc4(%rip), %xmm9
    subsd   %xmm9, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .Lc1_4(%rip), %xmm8
    addsd   %xmm8, %xmm7            /* b3 -> xmm7 */

    /* tau = |b1-b3| */
    movsd   %xmm5, %xmm8
    subsd   %xmm7, %xmm8
    andpd   .Lcabsmask(%rip), %xmm8 /* tau -> xmm8 */

    /* c1,c2,c3 */
    movsd   %xmm5, %xmm9
    addsd   .Leps(%rip), %xmm9
    movsd   %xmm8, %xmm10
    divsd   %xmm9, %xmm10
    addsd   .Lone(%rip), %xmm10      /* c1 -> xmm10 */

    movsd   %xmm6, %xmm9
    addsd   .Leps(%rip), %xmm9
    movsd   %xmm8, %xmm11
    divsd   %xmm9, %xmm11
    addsd   .Lone(%rip), %xmm11      /* c2 -> xmm11 */

    movsd   %xmm7, %xmm9
    addsd   .Leps(%rip), %xmm9
    movsd   %xmm8, %xmm12
    divsd   %xmm9, %xmm12
    addsd   .Lone(%rip), %xmm12      /* c3 -> xmm12 */

    /* right-face weights: ak = dk*ck, wk = ak/(a1+a2+a3) */
    movsd   %xmm10, %xmm13
    mulsd   .Ld1r(%rip), %xmm13
    movsd   %xmm11, %xmm14
    mulsd   .Ld2r(%rip), %xmm14
    movsd   %xmm12, %xmm15
    mulsd   .Ld3r(%rip), %xmm15

    movsd   %xmm13, %xmm9
    addsd   %xmm14, %xmm9
    addsd   %xmm15, %xmm9

    movsd   %xmm13, %xmm0
    divsd   %xmm9, %xmm0
    movsd   %xmm0, 64(%rsp)
    movsd   %xmm14, %xmm0
    divsd   %xmm9, %xmm0
    movsd   %xmm0, 72(%rsp)
    movsd   %xmm15, %xmm0
    divsd   %xmm9, %xmm0
    movsd   %xmm0, 80(%rsp)

    /* left-face weights */
    movsd   %xmm10, %xmm13
    mulsd   .Ld1l(%rip), %xmm13
    movsd   %xmm11, %xmm14
    mulsd   .Ld2l(%rip), %xmm14
    movsd   %xmm12, %xmm15
    mulsd   .Ld3l(%rip), %xmm15

    movsd   %xmm13, %xmm9
    addsd   %xmm14, %xmm9
    addsd   %xmm15, %xmm9

    movsd   %xmm13, %xmm0
    divsd   %xmm9, %xmm0
    movsd   %xmm0, 88(%rsp)
    movsd   %xmm14, %xmm0
    divsd   %xmm9, %xmm0
    movsd   %xmm0, 96(%rsp)
    movsd   %xmm15, %xmm0
    divsd   %xmm9, %xmm0
    movsd   %xmm0, 104(%rsp)

    /* reload s0..s4 (xmm0..xmm4 clobbered above) */
    movsd   0(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    movsd   16(%rsp), %xmm2
    movsd   24(%rsp), %xmm3
    movsd   32(%rsp), %xmm4

    /* r (right face), raw candidate */
    movsd   %xmm0, %xmm5
    mulsd   .Lc2(%rip), %xmm5
    movsd   %xmm1, %xmm6
    mulsd   .Lc7(%rip), %xmm6
    subsd   %xmm6, %xmm5
    movsd   %xmm2, %xmm6
    mulsd   .Lc11(%rip), %xmm6
    addsd   %xmm6, %xmm5
    mulsd   .Lc1_6(%rip), %xmm5
    movsd   64(%rsp), %xmm9
    mulsd   %xmm9, %xmm5               /* w1r*poly1r */

    movsd   %xmm2, %xmm7
    mulsd   .Lc5(%rip), %xmm7
    movsd   %xmm3, %xmm13
    mulsd   .Lc2(%rip), %xmm13
    movsd   %xmm7, %xmm9
    subsd   %xmm1, %xmm9
    addsd   %xmm13, %xmm9
    mulsd   .Lc1_6(%rip), %xmm9
    movsd   72(%rsp), %xmm6
    mulsd   %xmm6, %xmm9                /* w2r*poly2r */
    addsd   %xmm9, %xmm5

    movsd   %xmm2, %xmm6
    mulsd   .Lc2(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc5(%rip), %xmm7
    addsd   %xmm7, %xmm6
    subsd   %xmm4, %xmm6
    mulsd   .Lc1_6(%rip), %xmm6
    movsd   80(%rsp), %xmm7
    mulsd   %xmm7, %xmm6                 /* w3r*poly3r */
    addsd   %xmm6, %xmm5                 /* r raw -> xmm5 */

    /* l (left face), raw candidate */
    movsd   %xmm1, %xmm6
    mulsd   .Lc5(%rip), %xmm6
    movsd   %xmm6, %xmm13
    subsd   %xmm0, %xmm13
    movsd   %xmm2, %xmm7
    mulsd   .Lc2(%rip), %xmm7
    addsd   %xmm7, %xmm13
    mulsd   .Lc1_6(%rip), %xmm13
    movsd   88(%rsp), %xmm9
    mulsd   %xmm9, %xmm13                  /* w1l*poly1l */

    movsd   %xmm1, %xmm6
    mulsd   .Lc2(%rip), %xmm6
    movsd   %xmm2, %xmm7
    mulsd   .Lc5(%rip), %xmm7
    addsd   %xmm7, %xmm6
    subsd   %xmm3, %xmm6
    mulsd   .Lc1_6(%rip), %xmm6
    movsd   96(%rsp), %xmm7
    mulsd   %xmm7, %xmm6                   /* w2l*poly2l */
    addsd   %xmm6, %xmm13

    movsd   %xmm2, %xmm6
    mulsd   .Lc11(%rip), %xmm6
    movsd   %xmm3, %xmm7
    mulsd   .Lc7(%rip), %xmm7
    subsd   %xmm7, %xmm6
    movsd   %xmm4, %xmm7
    mulsd   .Lc2(%rip), %xmm7
    addsd   %xmm7, %xmm6
    mulsd   .Lc1_6(%rip), %xmm6
    movsd   104(%rsp), %xmm7
    mulsd   %xmm7, %xmm6                    /* w3l*poly3l */
    addsd   %xmm6, %xmm13                    /* l raw -> xmm13 */

    /* blend with flatness: r <- f*r + (1-f)*s2 ; l <- f*l + (1-f)*s2 */
    movsd   40(%rsp), %xmm9                  /* f */
    movsd   .Lone(%rip), %xmm10
    subsd   %xmm9, %xmm10                     /* 1-f */

    movsd   %xmm5, %xmm11
    mulsd   %xmm9, %xmm11
    movsd   %xmm2, %xmm12
    mulsd   %xmm10, %xmm12
    addsd   %xmm12, %xmm11                     /* r final -> xmm11 */

    movsd   %xmm13, %xmm14
    mulsd   %xmm9, %xmm14
    movsd   %xmm2, %xmm15
    mulsd   %xmm10, %xmm15
    addsd   %xmm15, %xmm14                     /* l final -> xmm14 */

    /* monotonicity check: if (r-s2)*(s2-l) <= 0 then r=l=s2 */
    movsd   %xmm11, %xmm5
    subsd   %xmm2, %xmm5                        /* r - s2 */
    movsd   %xmm2, %xmm6
    subsd   %xmm14, %xmm6                        /* s2 - l */
    mulsd   %xmm6, %xmm5                          /* product */
    xorpd   %xmm7, %xmm7
    comisd  %xmm7, %xmm5
    jp      .Lmono_skip
    ja      .Lmono_skip
    movsd   %xmm2, %xmm11
    movsd   %xmm2, %xmm14
.Lmono_skip:

    /* store r into qp[7*i+v] (via %r8 cell base), l into qm[7*i+v] (via %rdx cell base) */
    movsd   %xmm11, (%r8, %rcx, 8)
    movsd   %xmm14, (%rdx, %rcx, 8)

    inc     %rcx
    cmp     $7, %rcx
    jl      .Lloop_v

    /* clamp density (v=0) and pressure (v=4) for qm and qp of this cell */
    /* %r8 = qp cell base, %rdx = qm cell base (still valid) */
    movsd   48(%rsp), %xmm0        /* smalldens */
    movsd   (%r8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, (%r8)
    movsd   (%rdx), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdx)

    movsd   56(%rsp), %xmm0        /* smallpres */
    movsd   32(%r8), %xmm1
    maxsd   %xmm0, %xmm1
    movsd   %xmm1, 32(%r8)
    movsd   32(%rdx), %xmm2
    maxsd   %xmm0, %xmm2
    movsd   %xmm2, 32(%rdx)

    inc     %rbp
    cmp     %rbx, %rbp
    jl      .Lloop_i

.Ldone:
    add     $136, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size spark_weno, .-spark_weno

    .section .rodata
    .align 8
.Lc13_12:   .double 1.0833333333333333333
.Lc1_4:     .double 0.25
.Lc3:       .double 3.0
.Lc4:       .double 4.0
.Lone:      .double 1.0
.Leps:      .double 1e-36
.Lcabsmask: .quad 0x7fffffffffffffff
.Ld1r:      .double 0.1
.Ld2r:      .double 0.6
.Ld3r:      .double 0.3
.Ld1l:      .double 0.3
.Ld2l:      .double 0.6
.Ld3l:      .double 0.1
.Lc1_6:     .double 0.16666666666666666667
.Lc2:       .double 2.0
.Lc5:       .double 5.0
.Lc7:       .double 7.0
.Lc11:      .double 11.0
