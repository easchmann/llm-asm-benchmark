/* spark_weno: WENO-Z reconstruction, scalar SSE2, GNU as / AT&T / x86-64 SysV */

        .text
        .globl  spark_weno
        .type   spark_weno, @function

/*
 * Arguments:
 *   rdi = n
 *   rsi = q      (cell j at q + 56*(j+2) bytes, 7 doubles per cell)
 *   rdx = flat
 *   xmm0 = smalldens
 *   xmm1 = smallpres
 *   rcx = qm
 *   r8  = qp
 *
 * Stack frame (72 bytes):
 *   0(%rsp)  smalldens
 *   8(%rsp)  smallpres
 *  16(%rsp)  wp1   24(%rsp) wp2   32(%rsp) wp3
 *  40(%rsp)  wm1   48(%rsp) wm2   56(%rsp) wm3
 *  64(%rsp)  u+ (saved while computing u-)
 *
 * Register use in the cell loop:
 *   rsi  pointer to cell i-2 (advances 56 bytes per cell)
 *   rdx  flat + i
 *   rcx  qm + 7*i
 *   r8   qp + 7*i
 *   rdi  cells remaining
 *   r9   byte offset of variable v (0, 8, ..., 48)
 */
spark_weno:
        testq   %rdi, %rdi
        jle     .Lret
        subq    $72, %rsp
        movsd   %xmm0, 0(%rsp)
        movsd   %xmm1, 8(%rsp)

.Lcell:
        xorl    %r9d, %r9d

.Lvar:
        /* a=q[i-2], b=q[i-1], c=q[i], d=q[i+1], e=q[i+2] */
        movsd   (%rsi,%r9), %xmm2
        movsd   56(%rsi,%r9), %xmm3
        movsd   112(%rsi,%r9), %xmm4
        movsd   168(%rsi,%r9), %xmm5
        movsd   224(%rsi,%r9), %xmm6

        /* beta1 -> xmm8 */
        movapd  %xmm3, %xmm7
        addsd   %xmm3, %xmm7            /* 2b */
        movapd  %xmm2, %xmm8
        subsd   %xmm7, %xmm8            /* a-2b */
        addsd   %xmm4, %xmm8            /* a-2b+c */
        mulsd   %xmm8, %xmm8
        mulsd   C13_12(%rip), %xmm8
        movapd  %xmm3, %xmm7
        mulsd   C4(%rip), %xmm7         /* 4b */
        movapd  %xmm2, %xmm9
        subsd   %xmm7, %xmm9            /* a-4b */
        movapd  %xmm4, %xmm7
        mulsd   C3(%rip), %xmm7         /* 3c */
        addsd   %xmm7, %xmm9            /* a-4b+3c */
        mulsd   %xmm9, %xmm9
        mulsd   C1_4(%rip), %xmm9
        addsd   %xmm9, %xmm8            /* B1 */

        /* beta2 -> xmm9 */
        movapd  %xmm4, %xmm7
        addsd   %xmm4, %xmm7            /* 2c */
        movapd  %xmm3, %xmm9
        subsd   %xmm7, %xmm9            /* b-2c */
        addsd   %xmm5, %xmm9            /* b-2c+d */
        mulsd   %xmm9, %xmm9
        mulsd   C13_12(%rip), %xmm9
        movapd  %xmm3, %xmm10
        subsd   %xmm5, %xmm10           /* b-d */
        mulsd   %xmm10, %xmm10
        mulsd   C1_4(%rip), %xmm10
        addsd   %xmm10, %xmm9            /* B2 */

        /* beta3 -> xmm11 */
        movapd  %xmm5, %xmm7
        addsd   %xmm5, %xmm7            /* 2d */
        movapd  %xmm4, %xmm11
        subsd   %xmm7, %xmm11           /* c-2d */
        addsd   %xmm6, %xmm11           /* c-2d+e */
        mulsd   %xmm11, %xmm11
        mulsd   C13_12(%rip), %xmm11
        movapd  %xmm5, %xmm7
        mulsd   C4(%rip), %xmm7         /* 4d */
        movapd  %xmm4, %xmm10
        mulsd   C3(%rip), %xmm10        /* 3c */
        subsd   %xmm7, %xmm10           /* 3c-4d */
        addsd   %xmm6, %xmm10           /* 3c-4d+e */
        mulsd   %xmm10, %xmm10
        mulsd   C1_4(%rip), %xmm10
        addsd   %xmm10, %xmm11          /* B3 */

        /* tau5 = |B1 - B3| -> xmm13 */
        movapd  %xmm8, %xmm13
        subsd   %xmm11, %xmm13
        andpd   ABSMASK(%rip), %xmm13

        /* g_k = 1 + tau5/(B_k+eps): g1=xmm12, g2=xmm14, g3=xmm15 */
        movapd  %xmm8, %xmm7
        addsd   EPS(%rip), %xmm7
        movapd  %xmm13, %xmm12
        divsd   %xmm7, %xmm12
        addsd   ONE(%rip), %xmm12

        movapd  %xmm9, %xmm7
        addsd   EPS(%rip), %xmm7
        movapd  %xmm13, %xmm14
        divsd   %xmm7, %xmm14
        addsd   ONE(%rip), %xmm14

        movapd  %xmm11, %xmm7
        addsd   EPS(%rip), %xmm7
        movapd  %xmm13, %xmm15
        divsd   %xmm7, %xmm15
        addsd   ONE(%rip), %xmm15

        /* Unnormalised weights, stored on the stack */
        movapd  %xmm12, %xmm7
        mulsd   GP1(%rip), %xmm7
        movsd   %xmm7, 16(%rsp)         /* wp1 = 0.1*g1 */
        movapd  %xmm14, %xmm7
        mulsd   GP2(%rip), %xmm7
        movsd   %xmm7, 24(%rsp)         /* wp2 = 0.6*g2 */
        movapd  %xmm15, %xmm7
        mulsd   GP3(%rip), %xmm7
        movsd   %xmm7, 32(%rsp)         /* wp3 = 0.3*g3 */
        movapd  %xmm12, %xmm7
        mulsd   GM1(%rip), %xmm7
        movsd   %xmm7, 40(%rsp)         /* wm1 = 0.3*g1 */
        movapd  %xmm14, %xmm7
        mulsd   GM2(%rip), %xmm7
        movsd   %xmm7, 48(%rsp)         /* wm2 = 0.6*g2 */
        movapd  %xmm15, %xmm7
        mulsd   GM3(%rip), %xmm7
        movsd   %xmm7, 56(%rsp)         /* wm3 = 0.1*g3 */

        /* ---- plus side: Np = sum wp_k P_k ---- */
        xorpd   %xmm13, %xmm13

        /* P1 = a/3 - 7b/6 + 11c/6 */
        movapd  %xmm2, %xmm7
        mulsd   C1_3(%rip), %xmm7
        movapd  %xmm3, %xmm8
        mulsd   C7_6(%rip), %xmm8
        subsd   %xmm8, %xmm7
        movapd  %xmm4, %xmm8
        mulsd   C11_6(%rip), %xmm8
        addsd   %xmm8, %xmm7
        mulsd   16(%rsp), %xmm7
        addsd   %xmm7, %xmm13

        /* P2 = -b/6 + 5c/6 + d/3 */
        movapd  %xmm4, %xmm8
        mulsd   C5_6(%rip), %xmm8
        movapd  %xmm3, %xmm7
        mulsd   C1_6(%rip), %xmm7
        subsd   %xmm7, %xmm8
        movapd  %xmm5, %xmm7
        mulsd   C1_3(%rip), %xmm7
        addsd   %xmm7, %xmm8
        mulsd   24(%rsp), %xmm8
        addsd   %xmm8, %xmm13

        /* P3 = c/3 + 5d/6 - e/6 */
        movapd  %xmm4, %xmm7
        mulsd   C1_3(%rip), %xmm7
        movapd  %xmm5, %xmm8
        mulsd   C5_6(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movapd  %xmm6, %xmm8
        mulsd   C1_6(%rip), %xmm8
        subsd   %xmm8, %xmm7
        mulsd   32(%rsp), %xmm7
        addsd   %xmm7, %xmm13

        /* u+ = f*(Np/Sp) + (1-f)*c */
        movsd   16(%rsp), %xmm7
        addsd   24(%rsp), %xmm7
        addsd   32(%rsp), %xmm7         /* Sp */
        divsd   %xmm7, %xmm13
        movsd   (%rdx), %xmm7           /* f */
        mulsd   %xmm7, %xmm13
        movsd   ONE(%rip), %xmm8
        subsd   %xmm7, %xmm8            /* 1-f */
        mulsd   %xmm4, %xmm8
        addsd   %xmm8, %xmm13
        movsd   %xmm13, 64(%rsp)        /* save u+ */

        /* ---- minus side: Nm = sum wm_k M_k ---- */
        xorpd   %xmm13, %xmm13

        /* M1 = -a/6 + 5b/6 + c/3 */
        movapd  %xmm3, %xmm7
        mulsd   C5_6(%rip), %xmm7
        movapd  %xmm2, %xmm8
        mulsd   C1_6(%rip), %xmm8
        subsd   %xmm8, %xmm7
        movapd  %xmm4, %xmm8
        mulsd   C1_3(%rip), %xmm8
        addsd   %xmm8, %xmm7
        mulsd   40(%rsp), %xmm7
        addsd   %xmm7, %xmm13

        /* M2 = b/3 + 5c/6 - d/6 */
        movapd  %xmm3, %xmm7
        mulsd   C1_3(%rip), %xmm7
        movapd  %xmm4, %xmm8
        mulsd   C5_6(%rip), %xmm8
        addsd   %xmm8, %xmm7
        movapd  %xmm5, %xmm8
        mulsd   C1_6(%rip), %xmm8
        subsd   %xmm8, %xmm7
        mulsd   48(%rsp), %xmm7
        addsd   %xmm7, %xmm13

        /* M3 = 11c/6 - 7d/6 + e/3 */
        movapd  %xmm4, %xmm7
        mulsd   C11_6(%rip), %xmm7
        movapd  %xmm5, %xmm8
        mulsd   C7_6(%rip), %xmm8
        subsd   %xmm8, %xmm7
        movapd  %xmm6, %xmm8
        mulsd   C1_3(%rip), %xmm8
        addsd   %xmm8, %xmm7
        mulsd   56(%rsp), %xmm7
        addsd   %xmm7, %xmm13

        /* u- = f*(Nm/Sm) + (1-f)*c */
        movsd   40(%rsp), %xmm7
        addsd   48(%rsp), %xmm7
        addsd   56(%rsp), %xmm7         /* Sm */
        divsd   %xmm7, %xmm13
        movsd   (%rdx), %xmm7           /* f */
        mulsd   %xmm7, %xmm13
        movsd   ONE(%rip), %xmm8
        subsd   %xmm7, %xmm8            /* 1-f */
        mulsd   %xmm4, %xmm8
        addsd   %xmm8, %xmm13           /* u- in xmm13 */

        /* If (u+ - c)*(c - u-) <= 0, set u+ = u- = c */
        movsd   64(%rsp), %xmm7         /* u+ */
        movapd  %xmm7, %xmm8
        subsd   %xmm4, %xmm8            /* u+ - c */
        movapd  %xmm4, %xmm9
        subsd   %xmm13, %xmm9           /* c - u- */
        mulsd   %xmm9, %xmm8
        xorpd   %xmm10, %xmm10
        comisd  %xmm10, %xmm8
        ja      .Lkeep
        movapd  %xmm4, %xmm7
        movapd  %xmm4, %xmm13
.Lkeep:

        /* Clamp density (v=0) and pressure (v=4) */
        cmpq    $0, %r9
        jne     .Lnotdens
        movsd   0(%rsp), %xmm10         /* smalldens */
        maxsd   %xmm10, %xmm7
        maxsd   %xmm10, %xmm13
        jmp     .Lstore
.Lnotdens:
        cmpq    $32, %r9
        jne     .Lstore
        movsd   8(%rsp), %xmm10         /* smallpres */
        maxsd   %xmm10, %xmm7
        maxsd   %xmm10, %xmm13

.Lstore:
        movsd   %xmm13, (%rcx,%r9)      /* qm = u- */
        movsd   %xmm7, (%r8,%r9)        /* qp = u+ */

        addq    $8, %r9
        cmpq    $56, %r9
        jb      .Lvar

        /* next cell */
        addq    $56, %rsi
        addq    $8, %rdx
        addq    $56, %rcx
        addq    $56, %r8
        decq    %rdi
        jnz     .Lcell

        addq    $72, %rsp
.Lret:
        ret

        .size   spark_weno, .-spark_weno

        .section .rodata
        .balign 16
ABSMASK:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
        .balign 8
ONE:    .double 1.0
C1_3:   .double 0.33333333333333333
C1_6:   .double 0.16666666666666667
C5_6:   .double 0.83333333333333333
C7_6:   .double 1.1666666666666667
C11_6:  .double 1.8333333333333333
C13_12: .double 1.0833333333333333
C1_4:   .double 0.25
C3:     .double 3.0
C4:     .double 4.0
EPS:    .double 1e-36
GP1:    .double 0.1
GP2:    .double 0.6
GP3:    .double 0.3
GM1:    .double 0.3
GM2:    .double 0.6
GM3:    .double 0.1

        .section .note.GNU-stack,"",@progbits
