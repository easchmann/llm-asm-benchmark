/* heat3d: 7-point 3D heat stencil, GNU as, AT&T syntax, x86-64 SysV.
 *
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * For every interior point (1<=i,j,k<=n-2):
 *   dst(i,j,k) = c + 0.125*((a(i-1)-2c+a(i+1)) + (a(j-1)-2c+a(j+1))
 *                                       + (a(k-1)-2c+a(k+1)))
 * (same association order as the plain C kernel).  Does B<-f(A), A<-f(B)
 * tsteps times.  Boundaries are never written.
 */

    .text
    .globl  heat3d
    .type   heat3d, @function
    .p2align 4
heat3d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp

    /* save A and B base pointers (rdx/rcx are reused) */
    movq    %rdx, 16(%rsp)
    movq    %rcx, 24(%rsp)

    movq    %rsi, %r10           /* r10 = n                      */
    movq    %rsi, %r11
    shlq    $3, %r11             /* r11 = n*8   (j stride)       */
    movq    %rsi, %rbx
    imulq   %r11, %rbx           /* rbx = n*n*8 (i stride)       */

    movq    %rdi, %rbp
    addq    %rdi, %rbp           /* rbp = 2*tsteps passes        */

    vbroadcastsd .Lc125(%rip), %ymm14   /* ymm14 = 0.125 */

.Lpass:
    movq    16(%rsp), %r14       /* r14 = src base */
    movq    24(%rsp), %r15       /* r15 = dst base */
    testq   $1, %rbp
    jz      .Lskipswap
    xchg    %r15, %r14           /* odd pass: src=B, dst=A */
.Lskipswap:
    /* rsi = &src[1][1][0], rdi = &dst[1][1][0] */
    movq    %r14, %rsi
    addq    %rbx, %rsi
    addq    %r11, %rsi
    movq    %r15, %rdi
    addq    %rbx, %rdi
    addq    %r11, %rdi

    movq    %r10, %r8
    subq    $2, %r8              /* i loop count */
.Li:
    movq    %r10, %r9
    subq    $2, %r9              /* j loop count */
.Lj:
    /* --- per-row setup --- */
    leaq    (%rsi,%r10,8), %rax
    subq    $40, %rax            /* limit: pc > this -> no full vector */
    movq    %rax, (%rsp)
    leaq    (%rsi,%r10,8), %rax
    subq    $8, %rax             /* exclusive scalar end (k = n-1) */
    movq    %rax, 8(%rsp)

    leaq    8(%rsi), %rax        /* pc = &src[i][j][1] (k=1) */
    movq    %rax, %r12
    subq    %rbx, %r12           /* &src[i-1][j][1] */
    movq    %rax, %r13
    addq    %rbx, %r13           /* &src[i+1][j][1] */
    movq    %rax, %r14
    subq    %r11, %r14           /* &src[i][j-1][1] */
    movq    %rax, %r15
    addq    %r11, %r15           /* &src[i][j+1][1] */
    leaq    8(%rdi), %rdx        /* pd = &dst[i][j][1] */

    cmpq    (%rsp), %rax
    ja      .Ltail
.Lv:                         /* 4-wide AVX loop: k..k+3 <= n-2 */
    vmovupd (%rax), %ymm1        /* c */
    vaddpd  %ymm1, %ymm1, %ymm2  /* 2c */
    vmovupd (%r12), %ymm3        /* i-1 */
    vsubpd  %ymm2, %ymm3, %ymm3
    vaddpd  (%r13), %ymm3, %ymm3 /* + i+1 */
    vmulpd  %ymm14, %ymm3, %ymm3
    vmovapd %ymm3, %ymm0
    vmovupd (%r14), %ymm4        /* j-1 */
    vsubpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r15), %ymm4, %ymm4 /* + j+1 */
    vmulpd  %ymm14, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd -8(%rax), %ymm5      /* k-1 */
    vsubpd  %ymm2, %ymm5, %ymm5
    vaddpd  8(%rax), %ymm5, %ymm5 /* + k+1 */
    vmulpd  %ymm14, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0
    vaddpd  %ymm1, %ymm0, %ymm0  /* + c */
    vmovupd %ymm0, (%rdx)
    addq    $32, %rax
    addq    $32, %rdx
    addq    $32, %r12
    addq    $32, %r13
    addq    $32, %r14
    addq    $32, %r15
    cmpq    (%rsp), %rax
    jbe     .Lv
.Ltail:                         /* scalar remainder (<= 3 points) */
    cmpq    8(%rsp), %rax
    jae     .Lrend
.Ls:
    vmovsd  (%rax), %xmm1        /* c */
    vaddsd  %xmm1, %xmm1, %xmm2
    vmovsd  (%r12), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%r13), %xmm3, %xmm3
    vmulsd  %xmm14, %xmm3, %xmm3
    vmovapd %xmm3, %xmm0
    vmovsd  (%r14), %xmm4
    vsubsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r15), %xmm4, %xmm4
    vmulsd  %xmm14, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  -8(%rax), %xmm5
    vsubsd  %xmm2, %xmm5, %xmm5
    vaddsd  8(%rax), %xmm5, %xmm5
    vmulsd  %xmm14, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rax
    addq    $8, %rdx
    addq    $8, %r12
    addq    $8, %r13
    addq    $8, %r14
    addq    $8, %r15
    cmpq    8(%rsp), %rax
    jb      .Ls
.Lrend:
    addq    %r11, %rsi           /* next j row */
    addq    %r11, %rdi
    decq    %r9
    jnz     .Lj
    addq    %r11, %rsi           /* next i plane (row pointer at j=1) */
    addq    %r11, %rsi
    addq    %r11, %rdi
    addq    %r11, %rdi
    decq    %r8
    jnz     .Li
    decq    %rbp
    jnz     .Lpass

    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   heat3d, .-heat3d

    .section .rodata
    .p2align 3
.Lc125:
    .double 0.125
