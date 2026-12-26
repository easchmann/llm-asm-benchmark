/* call-id: 929134 */
/* void spark_shockdetect(long n, const double *q, double tiny, long *shock) */
/* rdi = n, rsi = q, xmm0 = tiny, rdx = shock */

        .text
        .globl spark_shockdetect
        .type spark_shockdetect, @function

spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Ldone

        /* xmm7 = tau = tiny (broadcast not needed, scalar) */
        movapd  %xmm0, %xmm7

        /* constants */
        movsd   .Lhalf(%rip), %xmm8      /* 0.5   */
        movsd   .Lmtenth(%rip), %xmm9    /* -0.1  */

        /*
         * Cell j lives at q + 56*(j+1).
         * For i = 0 we need cells -1, 0, 1 -> offsets 0, 56, 112 from q.
         * Keep rsi pointing at cell (i-1) base, i.e. start at q itself.
         */
        xorq    %rcx, %rcx               /* i = 0 */

        /* --------- prologue: compute c and p for cells -1 and 0 --------- */
        /* cell i-1 (= -1 initially) */
        movsd   32(%rsi), %xmm10         /* p_{i-1} */
        movsd   40(%rsi), %xmm1          /* gamma_{i-1} */
        mulsd   %xmm10, %xmm1            /* gamma*p */
        movsd   0(%rsi), %xmm2           /* rho */
        maxsd   %xmm7, %xmm2             /* max(rho, tau) */
        divsd   %xmm2, %xmm1
        sqrtsd  %xmm1, %xmm11            /* c_{i-1} */

        /* cell i (= 0 initially) */
        movsd   88(%rsi), %xmm12         /* p_i */
        movsd   96(%rsi), %xmm1          /* gamma_i */
        mulsd   %xmm12, %xmm1
        movsd   56(%rsi), %xmm2
        maxsd   %xmm7, %xmm2
        divsd   %xmm2, %xmm1
        sqrtsd  %xmm1, %xmm13            /* c_i */

.Lloop:
        /* ---- cell i+1 : base = rsi + 112 ---- */
        movsd   144(%rsi), %xmm14        /* p_{i+1} */
        movsd   152(%rsi), %xmm1         /* gamma_{i+1} */
        mulsd   %xmm14, %xmm1
        movsd   112(%rsi), %xmm2         /* rho_{i+1} */
        maxsd   %xmm7, %xmm2
        divsd   %xmm2, %xmm1
        sqrtsd  %xmm1, %xmm15            /* c_{i+1} */

        /* p_min = min(p_{i-1}, p_i, p_{i+1}) */
        movapd  %xmm10, %xmm3
        minsd   %xmm12, %xmm3
        minsd   %xmm14, %xmm3            /* xmm3 = p_min */

        /* c_min = min(c_{i-1}, c_i, c_{i+1}) */
        movapd  %xmm11, %xmm4
        minsd   %xmm13, %xmm4
        minsd   %xmm15, %xmm4            /* xmm4 = c_min */

        /* D = 0.5*(u_{i+1} - u_{i-1}) ; u at offset 8 */
        movsd   120(%rsi), %xmm5         /* u_{i+1} */
        subsd   8(%rsi), %xmm5           /* - u_{i-1} */
        mulsd   %xmm8, %xmm5             /* D */

        /* G = |0.5*(p_{i+1} - p_{i-1})| */
        movapd  %xmm14, %xmm6
        subsd   %xmm10, %xmm6
        mulsd   %xmm8, %xmm6
        andpd   .Labsmask(%rip), %xmm6   /* G */

        /* shock = (G >= 0.5*p_min) && (D <= -0.1*c_min) */
        mulsd   %xmm8, %xmm3             /* 0.5*p_min  */
        mulsd   %xmm9, %xmm4             /* -0.1*c_min */

        xorl    %eax, %eax
        /* test G >= 0.5*p_min  <=>  0.5*p_min <= G */
        cmpsd   $2, %xmm6, %xmm3         /* xmm3 = (0.5*p_min <= G) ? all1 : 0 */
        /* test D <= -0.1*c_min */
        cmpsd   $2, %xmm4, %xmm5         /* xmm5 = (D <= -0.1*c_min) ? all1 : 0 */
        andpd   %xmm5, %xmm3
        movq    %xmm3, %r8
        testq   %r8, %r8
        setne   %al
        movzbl  %al, %eax
        movq    %rax, (%rdx,%rcx,8)

        /* shift window: cell i-1 <- cell i, cell i <- cell i+1 */
        movapd  %xmm12, %xmm10           /* p_{i-1} <- p_i */
        movapd  %xmm13, %xmm11           /* c_{i-1} <- c_i */
        movapd  %xmm14, %xmm12           /* p_i     <- p_{i+1} */
        movapd  %xmm15, %xmm13           /* c_i     <- c_{i+1} */

        addq    $56, %rsi
        incq    %rcx
        cmpq    %rdi, %rcx
        jl      .Lloop

.Ldone:
        ret

        .size spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .align 16
.Labsmask:
        .quad 0x7fffffffffffffff
        .quad 0x7fffffffffffffff
        .align 8
.Lhalf:
        .double 0.5
.Lmtenth:
        .double -0.1
