/* jacobi1d: 1D Jacobi stencil, AVX implementation
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * for t in 0..tsteps-1:
 *     for i in 1..n-2: B[i] = (A[i-1] + A[i] + A[i+1]) / 3
 *     for i in 1..n-2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3
 *
 * Args: rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

    .text
    .globl  jacobi1d
    .type   jacobi1d, @function

jacobi1d:
    testq   %rdi, %rdi
    jle     .Lret
    cmpq    $3, %rsi
    jl      .Lret

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    movq    %rdi, %r12          /* tsteps */
    movq    %rsi, %r13          /* n */
    movq    %rdx, %r14          /* A */
    movq    %rcx, %rbx          /* B */

    /* count of interior elements = n - 2 */
    leaq    -2(%r13), %rbp      /* m = n - 2  (>= 1) */

    vbroadcastsd .Lthird(%rip), %ymm15

.Ltloop:
    /* ---- Phase 1: B[1..n-2] = stencil(A) ---- */
    movq    %r14, %rdi          /* src = A */
    movq    %rbx, %rsi          /* dst = B */
    call_inline_1:
    movq    %rbp, %rcx          /* remaining = m */
    xorq    %rax, %rax          /* index i-1 starting at 0 */

    cmpq    $4, %rcx
    jb      .Lp1_tail

.Lp1_vec:
    /* load A[i-1..], A[i..], A[i+1..] as unaligned 256-bit */
    vmovupd (%rdi,%rax,8), %ymm0
    vmovupd 8(%rdi,%rax,8), %ymm1
    vmovupd 16(%rdi,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rsi,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lp1_vec

.Lp1_tail:
    testq   %rcx, %rcx
    jz      .Lp1_done
.Lp1_scalar:
    vmovsd  (%rdi,%rax,8), %xmm0
    vaddsd  8(%rdi,%rax,8), %xmm0, %xmm0
    vaddsd  16(%rdi,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rsi,%rax,8)
    addq    $1, %rax
    subq    $1, %rcx
    jnz     .Lp1_scalar
.Lp1_done:

    /* ---- Phase 2: A[1..n-2] = stencil(B) ---- */
    movq    %rbx, %rdi          /* src = B */
    movq    %r14, %rsi          /* dst = A */
    movq    %rbp, %rcx
    xorq    %rax, %rax

    cmpq    $4, %rcx
    jb      .Lp2_tail

.Lp2_vec:
    vmovupd (%rdi,%rax,8), %ymm0
    vmovupd 8(%rdi,%rax,8), %ymm1
    vmovupd 16(%rdi,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rsi,%rax,8)
    addq    $4, %rax
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lp2_vec

.Lp2_tail:
    testq   %rcx, %rcx
    jz      .Lp2_done
.Lp2_scalar:
    vmovsd  (%rdi,%rax,8), %xmm0
    vaddsd  8(%rdi,%rax,8), %xmm0, %xmm0
    vaddsd  16(%rdi,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rsi,%rax,8)
    addq    $1, %rax
    subq    $1, %rcx
    jnz     .Lp2_scalar
.Lp2_done:

    subq    $1, %r12
    jnz     .Ltloop

    vzeroupper
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Lret:
    ret

    .size   jacobi1d, .-jacobi1d

    .section .rodata
    .align  8
.Lthird:
    .double 0.33333333333333331482961625624739
    .section .note.GNU-stack,"",@progbits
