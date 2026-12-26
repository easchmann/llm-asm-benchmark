/*
 * double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 * System V AMD64: rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl; result in xmm0.
 *
 * Cell layout (7 doubles, 56 bytes):
 *   [0]=rho  [1]=vx  [2]=vy  [3]=vz  [4]=p  [5]=gamma  [6]=rhoe
 *
 * Per cell: rate = (|vx| + sqrt(gamma*p/rho)) * (1/dx)
 * Keep the maximum using the exact source comparison
 *   rate*cfl > maxrate*cfl
 * Result: maxrate != 0.0 ? cfl/maxrate : DBL_MAX
 */
    .text
    .p2align 4
    .globl  spark_cfldt
    .type   spark_cfldt, @function
spark_cfldt:
    movsd    .Lone(%rip), %xmm2
    divsd    %xmm0, %xmm2              /* xmm2  = inv = 1.0/dx          */
    xorpd    %xmm3, %xmm3              /* xmm3  = maxrate = 0.0         */
    xorpd    %xmm4, %xmm4              /* xmm4  = maxrate*cfl = 0.0     */

    movapd   %xmm2, %xmm12
    unpcklpd %xmm12, %xmm12            /* xmm12 = [inv, inv]            */
    movapd   %xmm1, %xmm13
    unpcklpd %xmm13, %xmm13            /* xmm13 = [cfl, cfl]            */
    movsd    .Labs(%rip), %xmm5        /* xmm5  = scalar abs mask       */
    movapd   %xmm5, %xmm14
    unpcklpd %xmm14, %xmm14            /* xmm14 = [mask, mask]          */

    mov      %rdi, %rax
    and      $-2, %rax                 /* even part of n                */
    imul     $56, %rax, %rax
    add      %rsi, %rax                /* rax = end of paired cells     */
    mov      %rsi, %rcx                /* rcx = current cell pointer    */

    cmp      %rax, %rcx
    jae      .Ltail

    .p2align 4
.Lpairloop:                            /* process two adjacent cells    */
    movsd      (%rcx), %xmm6
    movhpd  56(%rcx), %xmm6            /* xmm6  = [rho0, rho1]          */
    movsd    8(%rcx), %xmm7
    movhpd  64(%rcx), %xmm7            /* xmm7  = [vx0, vx1]            */
    movsd   32(%rcx), %xmm8
    movhpd  88(%rcx), %xmm8            /* xmm8  = [p0, p1]              */
    movsd   40(%rcx), %xmm9
    movhpd  96(%rcx), %xmm9            /* xmm9  = [gamma0, gamma1]      */

    mulpd    %xmm8, %xmm9              /* gamma*p                       */
    divpd    %xmm6, %xmm9              /* gamma*p/rho                   */
    sqrtpd   %xmm9, %xmm9              /* sound speed                   */
    andpd    %xmm14, %xmm7             /* |vx|                          */
    addpd    %xmm9, %xmm7
    mulpd    %xmm12, %xmm7             /* xmm7  = rate (both lanes)     */
    movapd   %xmm7, %xmm10
    mulpd    %xmm13, %xmm10            /* xmm10 = rate*cfl (both lanes) */

    /* lane 0: if (rate*cfl > maxrate*cfl) update */
    comisd   %xmm4, %xmm10
    jbe      1f
    movapd   %xmm7, %xmm3
    movapd   %xmm10, %xmm4
1:
    /* lane 1: if (rate*cfl > maxrate*cfl) update */
    movhlps  %xmm10, %xmm11            /* high lane -> low              */
    movhlps  %xmm7, %xmm9
    comisd   %xmm4, %xmm11
    jbe      2f
    movapd   %xmm9, %xmm3
    movapd   %xmm11, %xmm4
2:
    add      $112, %rcx                /* two cells = 14 doubles        */
    cmp      %rax, %rcx
    jb       .Lpairloop

.Ltail:                                /* one leftover cell if n odd    */
    test     $1, %rdi
    jz       .Ldone
    movsd    40(%rcx), %xmm9           /* gamma                         */
    mulsd    32(%rcx), %xmm9           /* gamma*p                       */
    divsd     (%rcx), %xmm9            /* gamma*p/rho                   */
    sqrtsd   %xmm9, %xmm9
    movsd     8(%rcx), %xmm7           /* vx                            */
    andpd    %xmm5, %xmm7              /* |vx|                          */
    addsd    %xmm9, %xmm7
    mulsd    %xmm2, %xmm7              /* rate                          */
    movapd   %xmm7, %xmm10
    mulsd    %xmm1, %xmm10             /* rate*cfl                      */
    comisd   %xmm4, %xmm10
    jbe      .Ldone
    movapd   %xmm7, %xmm3
    movapd   %xmm10, %xmm4

.Ldone:
    xorpd    %xmm6, %xmm6
    ucomisd  %xmm6, %xmm3              /* maxrate != 0.0 ?              */
    je       .Lmax_is_zero
    movapd   %xmm1, %xmm0
    divsd    %xmm3, %xmm0              /* cfl / maxrate                 */
    ret
.Lmax_is_zero:
    movsd    .Ldblmax(%rip), %xmm0     /* DBL_MAX                       */
    ret
    .size   spark_cfldt, .-spark_cfldt

    .section .rodata
    .p2align 3
.Lone:
    .quad   0x3ff0000000000000         /* 1.0        */
.Labs:
    .quad   0x7fffffffffffffff         /* fabs mask  */
.Ldblmax:
    .quad   0x7fefffffffffffff         /* DBL_MAX    */

    .section .note.GNU-stack,"",@progbits
