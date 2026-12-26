/*
 *  void spark_shockdetect(long n, const double *q, double tiny, long *shock);
 *
 *  SysV AMD64:  rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 *  q holds cells -1 .. n, 7 doubles per cell, cell i at q + 56*(i+1):
 *      +0 density,  +8 x-vel,  +16 y-vel,  +24 z-vel,
 *      +32 pressure, +40 gamma, +48 internal energy
 *
 *  The loop keeps rsi = q + 56*i (i = current cell), so from rsi:
 *      cell i-1: rho +0,   u +8,   p +32,  gamma +40
 *      cell i  : rho +56,  u +64,  p +88,  gamma +96
 *      cell i+1: rho +112, u +120, p +144, gamma +152
 *
 *  shock[i] = 1  <=>  G >= 0.5*p_min  &&  D <= -0.1*c_min
 *  with  G      = |0.5*(p_{i+1} - p_{i-1})|
 *        D      =  0.5*(u_{i+1} - u_{i-1})
 *        p_min  = min(p_{i-1}, p_i, p_{i+1})
 *        c_j    = sqrt(gamma_j * p_j / max(rho_j, tiny))
 *        c_min  = min(c_{i-1}, c_i, c_{i+1})
 */

        .text
        .p2align 4
        .globl  spark_shockdetect
        .type   spark_shockdetect, @function
spark_shockdetect:
        testq   %rdi, %rdi
        jle     .Ldone

        .p2align 4
.Lloop:
        /* ---- pressures of the three cells ------------------------------ */
        movsd   32(%rsi),  %xmm1        /* p_{i-1} */
        movsd   88(%rsi),  %xmm2        /* p_i     */
        movsd   144(%rsi), %xmm3        /* p_{i+1} */

        /* p_min = min(p_{i-1}, p_i, p_{i+1})   (xmm4) */
        movapd  %xmm1, %xmm4
        minsd   %xmm2, %xmm4
        minsd   %xmm3, %xmm4

        /* G = |0.5*(p_{i+1} - p_{i-1})|        (xmm3) */
        subsd   %xmm1, %xmm3
        mulsd   .Lhalf(%rip), %xmm3
        andpd   .Labs(%rip),  %xmm3

        /* condition 1: G >= 0.5*p_min */
        mulsd   .Lhalf(%rip), %xmm4     /* 0.5*p_min */
        ucomisd %xmm4, %xmm3            /* compare G vs 0.5*p_min */
        jb      .Lzero                  /* G < 0.5*p_min (or unordered) */

        /* ---- D = 0.5*(u_{i+1} - u_{i-1}) ------------------------------- */
        movsd   120(%rsi), %xmm5        /* u_{i+1}  (cell i+1 x-velocity) */
        subsd   8(%rsi),   %xmm5        /* minus u_{i-1} */
        mulsd   .Lhalf(%rip), %xmm5     /* D */

        /* ---- sound speeds --------------------------------------------- */
        /* c_{i-1} = sqrt(gamma_{i-1}*p_{i-1} / max(rho_{i-1}, tiny)) */
        movsd   (%rsi), %xmm6           /* rho_{i-1} */
        maxsd   %xmm0,  %xmm6           /* max(rho, tiny) */
        movapd  %xmm1, %xmm7            /* p_{i-1} */
        mulsd   40(%rsi), %xmm7         /* gamma_{i-1}*p_{i-1} */
        divsd   %xmm6, %xmm7
        sqrtsd  %xmm7, %xmm7            /* c_{i-1} */

        /* c_i = sqrt(gamma_i*p_i / max(rho_i, tiny)) */
        movsd   56(%rsi), %xmm6
        maxsd   %xmm0,  %xmm6
        movapd  %xmm2, %xmm4            /* p_i */
        mulsd   96(%rsi), %xmm4         /* gamma_i*p_i */
        divsd   %xmm6, %xmm4
        sqrtsd  %xmm4, %xmm4            /* c_i */
        minsd   %xmm4, %xmm7            /* min(c_{i-1}, c_i) */

        /* c_{i+1} = sqrt(gamma_{i+1}*p_{i+1} / max(rho_{i+1}, tiny)) */
        movsd   112(%rsi), %xmm6
        maxsd   %xmm0,   %xmm6
        movsd   144(%rsi), %xmm4        /* p_{i+1} */
        mulsd   152(%rsi), %xmm4        /* gamma_{i+1}*p_{i+1} */
        divsd   %xmm6, %xmm4
        sqrtsd  %xmm4, %xmm4            /* c_{i+1} */
        minsd   %xmm4, %xmm7            /* c_min */

        /* condition 2: D <= -0.1*c_min */
        mulsd   .Ltenth(%rip), %xmm7    /* 0.1*c_min */
        xorpd   .Lsgn(%rip),   %xmm7    /* -0.1*c_min */
        ucomisd %xmm7, %xmm5            /* compare D vs -0.1*c_min */
        setbe   %al                     /* D <= -0.1*c_min (or unordered) */
        movzbl  %al, %eax
        movq    %rax, (%rdx)
        jmp     .Ladvance

.Lzero:
        movq    $0, (%rdx)

.Ladvance:
        addq    $56, %rsi               /* move to the next cell */
        addq    $8,  %rdx               /* next shock[i]        */
        decq    %rdi
        jne     .Lloop

.Ldone:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .p2align 4
.Lhalf:  .double 0.5
.Ltenth: .double 0.1
        .p2align 4
.Labs:   .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Lsgn:   .quad   0x8000000000000000, 0x8000000000000000

        .section .note.GNU-stack,"",@progbits
