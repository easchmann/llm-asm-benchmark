/* spark_shockdetect: shock detector
 *
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * q layout: 7 doubles per cell, cells -1 .. n, cell j starts at
 *           q + 56*(j+1) bytes.  Fields: rho,u,v,w,p,gamma,e
 *
 * call-id: 890126
 */

        .text
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
spark_shockdetect:
        movsd   %xmm0, %xmm15                   /* tau = tiny            */
        movsd   .LChalf(%rip),  %xmm14          /* 0.5                   */
        movsd   .LCmtenth(%rip), %xmm13         /* -0.1                  */

/* ---- load cell -1  ->  u_m=xmm1, p_m=xmm2, c_m=xmm3 ---------------- */
        movsd   (%rsi), %xmm4                   /* rho                   */
        maxsd   %xmm15, %xmm4                   /* max(rho,tau)          */
        movsd   32(%rsi), %xmm2                 /* p                     */
        movsd   40(%rsi), %xmm5                 /* gamma                 */
        mulsd   %xmm2, %xmm5                    /* gamma*p               */
        divsd   %xmm4, %xmm5
        sqrtsd  %xmm5, %xmm3                    /* c                     */
        movsd   8(%rsi), %xmm1                  /* u                     */

/* ---- load cell 0   ->  u_0=xmm6, p_0=xmm7, c_0=xmm8 ---------------- */
        movsd   56(%rsi), %xmm4
        maxsd   %xmm15, %xmm4
        movsd   88(%rsi), %xmm7
        movsd   96(%rsi), %xmm5
        mulsd   %xmm7, %xmm5
        divsd   %xmm4, %xmm5
        sqrtsd  %xmm5, %xmm8
        movsd   64(%rsi), %xmm6

        xorl    %ecx, %ecx                      /* i = 0                 */
        leaq    112(%rsi), %rax                 /* -> cell 1             */

        .p2align 4
.Lloop:
/* ---- load cell i+1 ->  u_p=xmm9, p_p=xmm10, c_p=xmm11 -------------- */
        movsd   (%rax), %xmm4
        maxsd   %xmm15, %xmm4
        movsd   32(%rax), %xmm10
        movsd   40(%rax), %xmm5
        mulsd   %xmm10, %xmm5
        divsd   %xmm4, %xmm5
        sqrtsd  %xmm5, %xmm11
        movsd   8(%rax), %xmm9

/* ---- 0.5 * p_min --------------------------------------------------- */
        movapd  %xmm2,  %xmm12
        minsd   %xmm7,  %xmm12
        minsd   %xmm10, %xmm12
        mulsd   %xmm14, %xmm12

/* ---- G = |0.5*(p_{i+1}-p_{i-1})| ----------------------------------- */
        movapd  %xmm10, %xmm0
        subsd   %xmm2,  %xmm0
        mulsd   %xmm14, %xmm0
        andpd   .LCabs(%rip), %xmm0

/* ---- -0.1 * c_min -------------------------------------------------- */
        movapd  %xmm3,  %xmm5
        minsd   %xmm8,  %xmm5
        minsd   %xmm11, %xmm5
        mulsd   %xmm13, %xmm5

/* ---- D = 0.5*(u_{i+1}-u_{i-1}) ------------------------------------- */
        movapd  %xmm9,  %xmm4
        subsd   %xmm1,  %xmm4
        mulsd   %xmm14, %xmm4

/* ---- shock_i = (G >= 0.5*p_min) && (D <= -0.1*c_min) --------------- */
        xorl    %r8d, %r8d
        comisd  %xmm12, %xmm0                   /* G  vs  0.5*p_min      */
        jb      .Lstore
        comisd  %xmm5,  %xmm4                   /* D  vs -0.1*c_min      */
        ja      .Lstore
        movl    $1, %r8d
.Lstore:
        movq    %r8, (%rdx,%rcx,8)

/* ---- slide the window --------------------------------------------- */
        movapd  %xmm6,  %xmm1
        movapd  %xmm7,  %xmm2
        movapd  %xmm8,  %xmm3
        movapd  %xmm9,  %xmm6
        movapd  %xmm10, %xmm7
        movapd  %xmm11, %xmm8

        addq    $56, %rax
        incq    %rcx
        cmpq    %rdi, %rcx
        jb      .Lloop

        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .p2align 4
.LCabs:
        .quad   0x7fffffffffffffff
        .quad   0x7fffffffffffffff
.LChalf:
        .double 0.5
.LCmtenth:
        .double -0.1

        .section .note.GNU-stack,"",@progbits
