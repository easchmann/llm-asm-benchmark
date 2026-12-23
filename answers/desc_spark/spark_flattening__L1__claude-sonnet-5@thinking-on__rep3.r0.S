/* call-id: 273249 */
/*
 * void spark_flattening(long n, const double *q, double *flat)
 *
 * SysV x86-64 calling convention:
 *   rdi = n
 *   rsi = q
 *   rdx = flat
 *
 * q layout: cell k (k in -3 .. n+2) starts at q + 56*(k+3) bytes
 *   (7 doubles per cell: density, ux, uy, uz, pressure, gamma, ie)
 *
 * We define qc = q + 168 so that the address of cell k is qc + 56*k.
 * Field offsets relative to a cell's base address:
 *   density = 0, ux = 8, uy = 16, uz = 24, pressure = 32, gamma = 40, ie = 48
 */

        .section .rodata
        .align 8
one:    .double 1.0
c85:    .double 0.85
ten:    .double 10.0
c75:    .double 0.75
two:    .double 2.0
eps:    .double 1e-99
        .align 16
absmask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff

        .text
        .globl spark_flattening
        .type spark_flattening, @function

/*
 * Macro DOFJ delta
 *  computes j = i + delta  (i held in %r8)
 *  addr      = qc + 56*j   (qc held in %r9)
 *  computes f, then does m = min(m, f) into %xmm0
 */
        .macro DOFJ delta
        leaq \delta(%r8), %r10
        imulq $56, %r10, %r11
        addq  %r9, %r11

        /* d1 = |p[j+1] - p[j-1]| */
        movsd -24(%r11), %xmm1
        movsd  88(%r11), %xmm2
        movsd  %xmm2, %xmm3
        subsd  %xmm1, %xmm3
        andpd  absmask(%rip), %xmm3      /* xmm3 = d1 */

        /* d2 = |p[j+2] - p[j-2]| */
        movsd -80(%r11), %xmm4
        movsd 144(%r11), %xmm5
        movsd  %xmm5, %xmm6
        subsd  %xmm4, %xmm6
        andpd  absmask(%rip), %xmm6      /* xmm6 = d2 */

        movsd  eps(%rip), %xmm7
        maxsd  %xmm7, %xmm6               /* xmm6 = max(d2, eps) */

        movsd  %xmm3, %xmm7
        divsd  %xmm6, %xmm7               /* xmm7 = beta = d1 / max(d2,eps) */

        movsd  40(%r11), %xmm8            /* gamma[j] */
        movsd  32(%r11), %xmm9            /* p[j] */
        mulsd  %xmm9, %xmm8               /* xmm8 = gamma*p */
        movsd  %xmm3, %xmm9
        divsd  %xmm8, %xmm9               /* xmm9 = z = d1 / (gamma*p) */

        /* f1 = clamp((0.85 - beta)*10, 0, 1) */
        movsd  c85(%rip), %xmm10
        subsd  %xmm7, %xmm10
        mulsd  ten(%rip), %xmm10
        xorpd  %xmm11, %xmm11
        maxsd  %xmm11, %xmm10
        movsd  one(%rip), %xmm11
        minsd  %xmm11, %xmm10             /* xmm10 = f (f1) */

        /* compare u[j+1] < u[j-1] */
        movsd -48(%r11), %xmm12           /* u[j-1] */
        movsd  64(%r11), %xmm13           /* u[j+1] */
        comisd %xmm12, %xmm13
        jb     .Luse_f2_\@

        movsd  one(%rip), %xmm10          /* else: f = 1 */
        jmp    .Lcombine_\@

.Luse_f2_\@:
        movsd  c75(%rip), %xmm14
        subsd  %xmm9, %xmm14              /* 0.75 - z */
        mulsd  two(%rip), %xmm14          /* *2 */
        xorpd  %xmm15, %xmm15
        maxsd  %xmm15, %xmm14
        movsd  one(%rip), %xmm15
        minsd  %xmm15, %xmm14             /* f2 clamped */
        maxsd  %xmm14, %xmm10             /* f = max(f1, f2) */

.Lcombine_\@:
        minsd  %xmm10, %xmm0              /* m = min(m, f) */
        .endm

spark_flattening:
        testq   %rdi, %rdi
        jle     .Ldone

        leaq    168(%rsi), %r9            /* qc */
        xorq    %r8, %r8                  /* i = 0 */

.Louter:
        movsd   one(%rip), %xmm0          /* m = 1.0 */

        DOFJ -1
        DOFJ 0
        DOFJ 1

        movsd   %xmm0, (%rdx,%r8,8)

        incq    %r8
        cmpq    %rdi, %r8
        jl      .Louter

.Ldone:
        ret

        .size spark_flattening, .-spark_flattening
