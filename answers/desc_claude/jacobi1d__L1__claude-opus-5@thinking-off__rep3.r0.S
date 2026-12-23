    .text
    .globl jacobi1d
    .type  jacobi1d, @function

/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 */
jacobi1d:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    testq   %rdi, %rdi
    jle     .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    movq    %rdi, %r12          /* tsteps */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %r15          /* B */

    /* count = n - 2  (number of interior elements, >= 1) */
    leaq    -2(%r13), %rbx

    /* broadcast 1/3 */
    vmovsd  .Lthird(%rip), %xmm3
    vbroadcastsd .Lthird(%rip), %ymm3

.Louter:
    /* ---- pass 1: B[i] = (A[i-1]+A[i]+A[i+1]) / 3 ---- */
    movq    %r14, %rdi          /* src = A */
    movq    %r15, %rsi          /* dst = B */
    call_pass1:
    movq    %rbx, %rax          /* remaining */
    xorq    %rcx, %rcx          /* i = 0 -> element index 1 */

    /* vector loop: process 4 at a time while remaining >= 4 */
    cmpq    $4, %rax
    jl      .Lp1_tail
.Lp1_vec:
    /* addresses: src + (i+1-1)*8 = src + i*8 */
    leaq    (%rdi,%rcx,8), %r8
    vmovupd (%r8), %ymm0        /* A[i-1..i+2] */
    vmovupd 8(%r8), %ymm1       /* A[i..i+3]   */
    vmovupd 16(%r8), %ymm2      /* A[i+1..i+4] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    leaq    (%rsi,%rcx,8), %r9
    vmovupd %ymm0, 8(%r9)
    addq    $4, %rcx
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .Lp1_vec

.Lp1_tail:
    testq   %rax, %rax
    jle     .Lp1_end
.Lp1_scalar:
    leaq    (%rdi,%rcx,8), %r8
    vmovsd  (%r8), %xmm0
    vaddsd  8(%r8), %xmm0, %xmm0
    vaddsd  16(%r8), %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  %xmm0, 8(%r9)
    incq    %rcx
    decq    %rax
    jg      .Lp1_scalar
.Lp1_end:

    /* ---- pass 2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3 ---- */
    movq    %r15, %rdi          /* src = B */
    movq    %r14, %rsi          /* dst = A */
    movq    %rbx, %rax
    xorq    %rcx, %rcx

    cmpq    $4, %rax
    jl      .Lp2_tail
.Lp2_vec:
    leaq    (%rdi,%rcx,8), %r8
    vmovupd (%r8), %ymm0
    vmovupd 8(%r8), %ymm1
    vmovupd 16(%r8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    leaq    (%rsi,%rcx,8), %r9
    vmovupd %ymm0, 8(%r9)
    addq    $4, %rcx
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .Lp2_vec

.Lp2_tail:
    testq   %rax, %rax
    jle     .Lp2_end
.Lp2_scalar:
    leaq    (%rdi,%rcx,8), %r8
    vmovsd  (%r8), %xmm0
    vaddsd  8(%r8), %xmm0, %xmm0
    vaddsd  16(%r8), %xmm0, %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    leaq    (%rsi,%rcx,8), %r9
    vmovsd  %xmm0, 8(%r9)
    incq    %rcx
    decq    %rax
    jg      .Lp2_scalar
.Lp2_end:

    decq    %r12
    jg      .Louter

    vzeroupper
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthird:
    .quad 0x3FD5555555555555      /* nearest double to 1/3 */

    .section .note.GNU-stack,"",@progbits
