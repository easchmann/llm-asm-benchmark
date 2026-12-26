/* jacobi2d.S
 * void jacobi2d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * Each sweep computes dst[i][j] = 0.2*(src[i][j]+src[i][j-1]+src[i][j+1]
 *                                     +src[i-1][j]+src[i+1][j])
 * for 1 <= i,j <= n-2.  We perform 2*tsteps sweeps, swapping src/dst
 * each time: A->B, B->A, ...
 */
    .text
    .globl  jacobi2d
    .p2align 4
jacobi2d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %r8           /* r8 = src (starts as A)      */
    movq    %rcx, %r9           /* r9 = dst (starts as B)      */
    addq    %rdi, %rdi          /* rdi = 2*tsteps (sweep count) */
    movq    %rsi, %rbx
    shlq    $3, %rbx            /* rbx = row stride in bytes   */
    leaq    -2(%rsi), %r13      /* r13 = n-2 (last interior)   */
    leaq    -5(%rsi), %rdx      /* rdx = n-5 (last 4-wide j)   */
    vbroadcastsd .LC0(%rip), %ymm15   /* 0.2 in all lanes */

.Lsweep:
    movq    $1, %r12            /* i = 1                       */
    movq    %r8, %r14           /* r14 = &src[i-1][0]          */
    leaq    (%r8,%rbx), %r15    /* r15 = &src[i][0]            */
    leaq    (%r8,%rbx,2), %rbp  /* rbp = &src[i+1][0]          */
    leaq    (%r9,%rbx), %r11    /* r11 = &dst[i][0]            */
.Lrow:
    cmpq    %r13, %r12          /* while (i <= n-2)            */
    jg      .Lrowdone
    movq    $1, %rax            /* j = 1                       */

    /* vector part: 4 columns per iteration */
.Lvec:
    cmpq    %rdx, %rax          /* while (j <= n-5)            */
    jg      .Lvecend
    vmovupd -8(%r15,%rax,8), %ymm0    /* left                */
    vaddpd  (%r15,%rax,8), %ymm0, %ymm0   /* + center        */
    vaddpd  8(%r15,%rax,8), %ymm0, %ymm0  /* + right         */
    vaddpd  (%r14,%rax,8), %ymm0, %ymm0   /* + up            */
    vaddpd  (%rbp,%rax,8), %ymm0, %ymm0   /* + down          */
    vmulpd  %ymm15, %ymm0, %ymm0          /* * 0.2           */
    vmovupd %ymm0, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lvec
.Lvecend:

    /* scalar remainder */
.Lscalar:
    cmpq    %r13, %rax          /* while (j <= n-2)            */
    jg      .Lscalardone
    vmovsd  -8(%r15,%rax,8), %xmm0
    vaddsd  (%r15,%rax,8), %xmm0, %xmm0
    vaddsd  8(%r15,%rax,8), %xmm0, %xmm0
    vaddsd  (%r14,%rax,8), %xmm0, %xmm0
    vaddsd  (%rbp,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rax,8)
    incq    %rax
    jmp     .Lscalar
.Lscalardone:
    addq    %rbx, %r14          /* advance all row pointers    */
    addq    %rbx, %r15
    addq    %rbx, %rbp
    addq    %rbx, %r11
    incq    %r12
    jmp     .Lrow
.Lrowdone:
    xchgq   %r8, %r9            /* swap src/dst                */
    decq    %rdi
    jnz     .Lsweep

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .section .rodata
    .p2align 3
.LC0:
    .double 0.2
