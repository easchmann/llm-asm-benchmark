/*
 *  void spark_shockdetect(long n, const double *q, double tiny, long *shock);
 *
 *  SysV AMD64:  rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 *  Cell layout: cell i (i = -1 .. n) occupies q + 56*(i+1), 7 doubles each:
 *      +0  density   +8  x-velocity  +16 y-velocity  +24 z-velocity
 *      +32 pressure  +40 gamma       +48 internal energy
 *
 *  For cell i the used per-cell offsets relative to base = q + 56*i are:
 *      cell i-1: rho +0,  u +8,   p +32,  gamma +40
 *      cell i  : rho +56, u +64,  p +88,  gamma +96
 *      cell i+1: rho +112,u +120, p +144, gamma +152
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
        /* --- pressure stencil ------------------------------------- */
        movsd   32(%rsi), %xmm1          /* p_{i-1} */
        movsd   88(%rsi), %xmm2          /* p_i     */
        movsd   144(%rsi), %xmm3         /* p_{i+1} */

        minsd   %xmm1, %xmm2
        minsd   %xmm3, %xmm2             /* p_min */
        subsd   %xmm1, %xmm3             /* p_{i+1} - p_{i-1} */
        mulsd   .Lhalf(%rip), %xmm3
        andpd   .Labs(%rip), %xmm3       /* G = |0.5*(p_{i+1}-p_{i-1})| */
        mulsd   .Lhalf(%rip), %xmm2      /* 0.5 * p_min */

        ucomisd %xmm2, %xmm3             /* G ? 0.5*p_min */
        jb      .Lzero                   /* fails first condition */

        /* --- D_i = 0.5*(u_{i+1} - u_{i-1}) ------------------------ */
        movsd   136(%rsi), %xmm5
        subsd   8(%rsi), %xmm5
        mulsd   .Lhalf(%rip), %xmm5

        /* --- c_{i-1} = sqrt(gamma*p / max(rho, tiny)) ------------- */
        movsd   (%rsi), %xmm4
        maxsd   %xmm0, %xmm4
        mulsd   40(%rsi), %xmm1          /* gamma_{i-1} * p_{i-1} */
        divsd   %xmm4, %xmm1
        sqrtsd  %xmm1, %xmm1

        /* --- c_i -------------------------------------------------- */
        movsd   88(%rsi), %xmm3
        mulsd   96(%rsi), %xmm3          /* gamma_i * p_i */
        movsd   56(%rsi), %xmm4
        maxsd   %xmm0, %xmm4
        divsd   %xmm4, %xmm3
        sqrtsd  %xmm3, %xmm3

        /* --- c_{i+1} --------------------------------------------- */
        movsd   144(%rsi), %xmm6
        mulsd   152(%rsi), %xmm6         /* gamma_{i+1} * p_{i+1} */
        movsd   112(%rsi), %xmm7
        maxsd   %xmm0, %xmm7
        divsd   %xmm7, %xmm6
        sqrtsd  %xmm6, %xmm6

        minsd   %xmm3, %xmm1
        minsd   %xmm6, %xmm1             /* c_min */
        mulsd   .Lone(%rip), %xmm1       /* 0.1 * c_min */
        xorpd   .Lsgn(%rip), %xmm1       /* -0.1 * c_min */

        ucomisd %xmm1, %xmm5             /* D ? -0.1*c_min */
        setbe   %al                      /* D <= -0.1*c_min */
        movzbq  %al, %rax
        movq    %rax, (%rdx)
        jmp     .Ladvance

.Lzero:
        movq    $0, (%rdx)

.Ladvance:
        addq    $56, %rsi                /* next cell i-1 */
        addq    $8, %rdx                 /* next shock[i] */
        decq    %rdi
        jne     .Lloop

.Ldone:
        ret
        .size   spark_shockdetect, .-spark_shockdetect

        .section .rodata
        .p2align 4
.Lhalf: .double 0.5
.Lone:  .double 0.1
        .p2align 4
.Labs:  .quad   0x7fffffffffffffff, 0x7fffffffffffffff
.Lsgn:  .quad   0x8000000000000000, 0x8000000000000000

        .section .note.GNU-stack,"",@progbits
