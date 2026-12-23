    .text
    .globl jacobi1d
    .type   jacobi1d, @function

/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

jacobi1d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rsi, %r8
    subq    $2, %r8                 /* count of interior elements */
    jle     .Ldone

    movq    %rdi, %r12              /* tsteps */
    movq    %rdx, %r13              /* A */
    movq    %rcx, %r14              /* B */

    vbroadcastsd .Lthree(%rip), %ymm15

.Ltloop:
    /* ---- pass 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 ---- */
    movq    %r13, %rsi
    movq    %r14, %rdi
    movq    %r8,  %rcx
    xorq    %rax, %rax

    cmpq    $4, %rcx
    jb      .Lp1_tail
    movq    %rcx, %rbx
    andq    $-4, %rbx

.Lp1_vec:
    vmovupd (%rsi,%rax,8), %ymm0            /* A[i-1 .. i+2] */
    vmovupd 8(%rsi,%rax,8), %ymm1           /* A[i   .. i+3] */
    vmovupd 16(%rsi,%rax,8), %ymm2          /* A[i+1 .. i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdi,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lp1_vec

.Lp1_tail:
    cmpq    %rcx, %rax
    jae     .Lp1_end
.Lp1_scalar:
    vmovsd  (%rsi,%rax,8), %xmm0
    vaddsd  8(%rsi,%rax,8), %xmm0, %xmm0
    vaddsd  16(%rsi,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdi,%rax,8)
    addq    $1, %rax
    cmpq    %rcx, %rax
    jb      .Lp1_scalar
.Lp1_end:

    /* ---- pass 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 ---- */
    movq    %r14, %rsi
    movq    %r13, %rdi
    movq    %r8,  %rcx
    xorq    %rax, %rax

    cmpq    $4, %rcx
    jb      .Lp2_tail
    movq    %rcx, %rbx
    andq    $-4, %rbx

.Lp2_vec:
    vmovupd (%rsi,%rax,8), %ymm0
    vmovupd 8(%rsi,%rax,8), %ymm1
    vmovupd 16(%rsi,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vdivpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdi,%rax,8)
    addq    $4, %rax
    cmpq    %rbx, %rax
    jb      .Lp2_vec

.Lp2_tail:
    cmpq    %rcx, %rax
    jae     .Lp2_end
.Lp2_scalar:
    vmovsd  (%rsi,%rax,8), %xmm0
    vaddsd  8(%rsi,%rax,8), %xmm0, %xmm0
    vaddsd  16(%rsi,%rax,8), %xmm0, %xmm0
    vdivsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdi,%rax,8)
    addq    $1, %rax
    cmpq    %rcx, %rax
    jb      .Lp2_scalar
.Lp2_end:

    subq    $1, %r12
    jnz     .Ltloop

    vzeroupper
.Ldone:
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
.Lthree:
    .double 3.0

    .section .note.GNU-stack,"",@progbits
