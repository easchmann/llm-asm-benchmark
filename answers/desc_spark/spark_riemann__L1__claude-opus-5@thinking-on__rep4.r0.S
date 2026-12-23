/* spark_riemann: HLLC / HLLE Riemann solver, x86-64 SysV, SSE2 */

        .text
        .globl  spark_riemann
        .type   spark_riemann, @function

/* ---------------------------------------------------------------
   Arguments:
     rdi = n
     rsi = qm
     rdx = qp
     rcx = shock
     r8  = hybrid
     xmm0= tiny
     r9  = flux

   Stack frame (offsets from %rsp):
       0 .. 32   UL[0..4]
      40 .. 72   FL[0..4]
      80 ..112   UR[0..4]
     120 ..152   FR[0..4]

   Persistent registers:
     xmm15 = tiny
     xmm14 = 0.0
     xmm13 = SL
     xmm12 = SR
     r10 = n, rax = f
     r12 = left state ptr, r13 = right state ptr, r14 = output ptr
   --------------------------------------------------------------- */

spark_riemann:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15
        subq    $200, %rsp

        movapd  %xmm0, %xmm15           /* tiny */
        xorpd   %xmm14, %xmm14          /* 0.0  */
        movq    %rdi, %r10              /* n */
        xorq    %rax, %rax              /* f = 0 */

.Lface:
        movq    %rax, %r11
        imulq   $56, %r11, %r11
        leaq    (%rdx,%r11), %r12       /* L = qp + 56*f           */
        leaq    56(%rsi,%r11), %r13     /* R = qm + 56*(f+1)       */
        movq    %rax, %r11
        imulq   $40, %r11, %r11
        leaq    (%r9,%r11), %r14        /* out = flux + 40*f       */

        /* ---- tiny checks: rho_L, rho_R, p_L, p_R ---- */
        movsd   0(%r12), %xmm0
        ucomisd %xmm14, %xmm0
        jbe     1f
        ucomisd %xmm15, %xmm0
        jb      .Lzero
1:
        movsd   0(%r13), %xmm0
        ucomisd %xmm14, %xmm0
        jbe     2f
        ucomisd %xmm15, %xmm0
        jb      .Lzero
2:
        movsd   32(%r12), %xmm0
        ucomisd %xmm14, %xmm0
        jbe     3f
        ucomisd %xmm15, %xmm0
        jb      .Lzero
3:
        movsd   32(%r13), %xmm0
        ucomisd %xmm14, %xmm0
        jbe     4f
        ucomisd %xmm15, %xmm0
        jb      .Lzero
4:

        /* ---- sound speeds ---- */
        movsd   40(%r12), %xmm0         /* gamma_L */
        mulsd   32(%r12), %xmm0         /* * p_L   */
        divsd   0(%r12), %xmm0          /* / rho_L */
        sqrtsd  %xmm0, %xmm0            /* c_L */

        movsd   40(%r13), %xmm1
        mulsd   32(%r13), %xmm1
        divsd   0(%r13), %xmm1
        sqrtsd  %xmm1, %xmm1            /* c_R */

        movsd   8(%r12), %xmm2          /* u_L */
        movsd   8(%r13), %xmm3          /* u_R */

        movapd  %xmm2, %xmm4
        subsd   %xmm0, %xmm4            /* u_L - c_L */
        movapd  %xmm3, %xmm5
        subsd   %xmm1, %xmm5            /* u_R - c_R */
        minsd   %xmm5, %xmm4
        movapd  %xmm4, %xmm13           /* SL */

        addsd   %xmm2, %xmm0            /* u_L + c_L */
        addsd   %xmm3, %xmm1            /* u_R + c_R */
        maxsd   %xmm1, %xmm0
        movapd  %xmm0, %xmm12           /* SR */

        /* ================= left state: U_L, F_L ================= */
        movsd   0(%r12), %xmm0          /* rho */
        movsd   8(%r12), %xmm1          /* u   */
        movsd   16(%r12), %xmm2         /* v   */
        movsd   24(%r12), %xmm3         /* w   */
        movsd   32(%r12), %xmm4         /* p   */

        movapd  %xmm1, %xmm5
        mulsd   %xmm5, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        movapd  %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5            /* u^2+v^2+w^2 */

        movsd   .LChalf(%rip), %xmm7
        mulsd   %xmm0, %xmm7            /* 0.5*rho */
        mulsd   %xmm5, %xmm7
        addsd   48(%r12), %xmm7         /* E_L */

        movsd   %xmm0, 0(%rsp)          /* UL0 = rho */
        movapd  %xmm0, %xmm6
        mulsd   %xmm1, %xmm6            /* rho*u */
        movsd   %xmm6, 8(%rsp)          /* UL1 */
        movapd  %xmm0, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, 16(%rsp)         /* UL2 = rho*v */
        movapd  %xmm0, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, 24(%rsp)         /* UL3 = rho*w */
        movsd   %xmm7, 32(%rsp)         /* UL4 = E */

        movsd   %xmm6, 40(%rsp)         /* FL0 = rho*u */
        movapd  %xmm6, %xmm10
        mulsd   %xmm1, %xmm10
        addsd   %xmm4, %xmm10
        movsd   %xmm10, 48(%rsp)        /* FL1 = rho*u*u + p */
        movapd  %xmm6, %xmm10
        mulsd   %xmm2, %xmm10
        movsd   %xmm10, 56(%rsp)        /* FL2 = rho*u*v */
        movapd  %xmm6, %xmm10
        mulsd   %xmm3, %xmm10
        movsd   %xmm10, 64(%rsp)        /* FL3 = rho*u*w */
        movapd  %xmm7, %xmm10
        addsd   %xmm4, %xmm10
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, 72(%rsp)        /* FL4 = (E+p)*u */

        /* ================= right state: U_R, F_R ================= */
        movsd   0(%r13), %xmm0
        movsd   8(%r13), %xmm1
        movsd   16(%r13), %xmm2
        movsd   24(%r13), %xmm3
        movsd   32(%r13), %xmm4

        movapd  %xmm1, %xmm5
        mulsd   %xmm5, %xmm5
        movapd  %xmm2, %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5
        movapd  %xmm3, %xmm6
        mulsd   %xmm6, %xmm6
        addsd   %xmm6, %xmm5

        movsd   .LChalf(%rip), %xmm7
        mulsd   %xmm0, %xmm7
        mulsd   %xmm5, %xmm7
        addsd   48(%r13), %xmm7         /* E_R */

        movsd   %xmm0, 80(%rsp)
        movapd  %xmm0, %xmm6
        mulsd   %xmm1, %xmm6
        movsd   %xmm6, 88(%rsp)
        movapd  %xmm0, %xmm8
        mulsd   %xmm2, %xmm8
        movsd   %xmm8, 96(%rsp)
        movapd  %xmm0, %xmm9
        mulsd   %xmm3, %xmm9
        movsd   %xmm9, 104(%rsp)
        movsd   %xmm7, 112(%rsp)

        movsd   %xmm6, 120(%rsp)
        movapd  %xmm6, %xmm10
        mulsd   %xmm1, %xmm10
        addsd   %xmm4, %xmm10
        movsd   %xmm10, 128(%rsp)
        movapd  %xmm6, %xmm10
        mulsd   %xmm2, %xmm10
        movsd   %xmm10, 136(%rsp)
        movapd  %xmm6, %xmm10
        mulsd   %xmm3, %xmm10
        movsd   %xmm10, 144(%rsp)
        movapd  %xmm7, %xmm10
        addsd   %xmm4, %xmm10
        mulsd   %xmm1, %xmm10
        movsd   %xmm10, 152(%rsp)

        /* ---- choose solver ---- */
        testq   %r8, %r8
        jz      .Lhllc
        cmpq    $0, (%rcx,%rax,8)
        jne     .Lhlle
        cmpq    $0, 8(%rcx,%rax,8)
        jne     .Lhlle
        jmp     .Lhllc

/* =========================== HLLE =========================== */
.Lhlle:
        ucomisd %xmm14, %xmm13          /* SL vs 0 */
        ja      .LcopyFL                /* SL > 0  */
        ucomisd %xmm14, %xmm12          /* SR vs 0 */
        jb      .LcopyFR                /* SR < 0  */

        movapd  %xmm12, %xmm11
        subsd   %xmm13, %xmm11          /* SR - SL */
        movapd  %xmm12, %xmm10
        mulsd   %xmm13, %xmm10          /* SR*SL   */

        xorq    %rbx, %rbx
.Lhlle_loop:
        movsd   40(%rsp,%rbx,8), %xmm0  /* FL[i] */
        mulsd   %xmm12, %xmm0           /* SR*FL */
        movsd   120(%rsp,%rbx,8), %xmm1 /* FR[i] */
        mulsd   %xmm13, %xmm1           /* SL*FR */
        subsd   %xmm1, %xmm0
        movsd   80(%rsp,%rbx,8), %xmm2  /* UR[i] */
        subsd   0(%rsp,%rbx,8), %xmm2   /* UR-UL */
        mulsd   %xmm10, %xmm2
        addsd   %xmm2, %xmm0
        divsd   %xmm11, %xmm0
        movsd   %xmm0, (%r14,%rbx,8)
        incq    %rbx
        cmpq    $5, %rbx
        jl      .Lhlle_loop
        jmp     .Lnext

/* =========================== HLLC =========================== */
.Lhllc:
        ucomisd %xmm14, %xmm13
        jae     .LcopyFL                /* SL >= 0 */

        movsd   8(%r13), %xmm4          /* u_R */
        movapd  %xmm12, %xmm5
        subsd   %xmm4, %xmm5            /* b = SR - u_R */
        movsd   8(%r12), %xmm6          /* u_L */
        movapd  %xmm13, %xmm7
        subsd   %xmm6, %xmm7            /* a = SL - u_L */

        movsd   88(%rsp), %xmm0         /* rho_R*u_R */
        mulsd   %xmm5, %xmm0
        movsd   8(%rsp), %xmm1          /* rho_L*u_L */
        mulsd   %xmm7, %xmm1
        subsd   %xmm1, %xmm0
        addsd   32(%r12), %xmm0         /* + p_L */
        subsd   32(%r13), %xmm0         /* - p_R */

        movsd   80(%rsp), %xmm2         /* rho_R */
        mulsd   %xmm5, %xmm2
        movsd   0(%rsp), %xmm3          /* rho_L */
        mulsd   %xmm7, %xmm3            /* rho_L*a */
        subsd   %xmm3, %xmm2            /* denominator */
        divsd   %xmm2, %xmm0            /* qs */

        movapd  %xmm0, %xmm1
        subsd   %xmm6, %xmm1            /* qs - u_L */
        mulsd   %xmm3, %xmm1            /* *(rho_L*a) */
        addsd   32(%r12), %xmm1
        movapd  %xmm1, %xmm10           /* ps */

        ucomisd %xmm14, %xmm0           /* qs vs 0 */
        jae     .Lhllc_L
        ucomisd %xmm14, %xmm12          /* SR vs 0 */
        jae     .Lhllc_R
        jmp     .LcopyFR

.Lhllc_L:
        movq    %r12, %rbx
        xorl    %r15d, %r15d
        movapd  %xmm13, %xmm11          /* S = SL */
        jmp     .Lhllc_common
.Lhllc_R:
        movq    %r13, %rbx
        movl    $80, %r15d
        movapd  %xmm12, %xmm11          /* S = SR */

.Lhllc_common:
        movapd  %xmm11, %xmm8
        subsd   %xmm0, %xmm8            /* d = S - qs */
        movsd   8(%rbx), %xmm9          /* u_K */
        movapd  %xmm11, %xmm1
        subsd   %xmm9, %xmm1            /* S - u_K */

        movsd   0(%rbx), %xmm2          /* rho_K */
        mulsd   %xmm1, %xmm2
        divsd   %xmm8, %xmm2            /* t = rho_K*(S-u_K)/d */

        /* component 0 */
        movapd  %xmm2, %xmm3
        subsd   0(%rsp,%r15), %xmm3
        mulsd   %xmm11, %xmm3
        addsd   40(%rsp,%r15), %xmm3
        movsd   %xmm3, 0(%r14)

        /* component 1 */
        movapd  %xmm2, %xmm3
        mulsd   %xmm0, %xmm3            /* t*qs */
        subsd   8(%rsp,%r15), %xmm3
        mulsd   %xmm11, %xmm3
        addsd   48(%rsp,%r15), %xmm3
        movsd   %xmm3, 8(%r14)

        /* component 2 */
        movsd   16(%rsp,%r15), %xmm3    /* rho_K*v_K */
        mulsd   %xmm1, %xmm3
        divsd   %xmm8, %xmm3
        subsd   16(%rsp,%r15), %xmm3
        mulsd   %xmm11, %xmm3
        addsd   56(%rsp,%r15), %xmm3
        movsd   %xmm3, 16(%r14)

        /* component 3 */
        movsd   24(%rsp,%r15), %xmm3    /* rho_K*w_K */
        mulsd   %xmm1, %xmm3
        divsd   %xmm8, %xmm3
        subsd   24(%rsp,%r15), %xmm3
        mulsd   %xmm11, %xmm3
        addsd   64(%rsp,%r15), %xmm3
        movsd   %xmm3, 24(%r14)

        /* component 4 */
        movsd   32(%rsp,%r15), %xmm3    /* E_K */
        mulsd   %xmm1, %xmm3
        divsd   %xmm8, %xmm3
        movapd  %xmm10, %xmm4           /* ps */
        mulsd   %xmm0, %xmm4            /* ps*qs */
        movsd   32(%rbx), %xmm5         /* p_K */
        mulsd   %xmm9, %xmm5            /* p_K*u_K */
        subsd   %xmm5, %xmm4
        divsd   %xmm8, %xmm4
        addsd   %xmm4, %xmm3            /* Us4 */
        subsd   32(%rsp,%r15), %xmm3
        mulsd   %xmm11, %xmm3
        addsd   72(%rsp,%r15), %xmm3
        movsd   %xmm3, 32(%r14)
        jmp     .Lnext

/* ======================= flux copies ======================= */
.LcopyFL:
        movupd  40(%rsp), %xmm0
        movupd  56(%rsp), %xmm1
        movsd   72(%rsp), %xmm2
        movupd  %xmm0, 0(%r14)
        movupd  %xmm1, 16(%r14)
        movsd   %xmm2, 32(%r14)
        jmp     .Lnext

.LcopyFR:
        movupd  120(%rsp), %xmm0
        movupd  136(%rsp), %xmm1
        movsd   152(%rsp), %xmm2
        movupd  %xmm0, 0(%r14)
        movupd  %xmm1, 16(%r14)
        movsd   %xmm2, 32(%r14)
        jmp     .Lnext

.Lzero:
        xorpd   %xmm0, %xmm0
        movupd  %xmm0, 0(%r14)
        movupd  %xmm0, 16(%r14)
        movsd   %xmm0, 32(%r14)

.Lnext:
        incq    %rax
        cmpq    %r10, %rax
        jle     .Lface

        addq    $200, %rsp
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   spark_riemann, .-spark_riemann

        .section .rodata
        .align  8
.LChalf:
        .double 0.5

        .section .note.GNU-stack,"",@progbits
