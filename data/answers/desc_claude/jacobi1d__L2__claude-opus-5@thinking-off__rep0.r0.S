    .text
    .globl jacobi1d
    .type jacobi1d, @function

// void jacobi1d(long tsteps, long n, double *A, double *B)
//   rdi = tsteps, rsi = n, rdx = A, rcx = B
//
// Each time step:
//   B[i] = (A[i-1] + A[i] + A[i+1]) / 3   for 1 <= i <= n-2
//   A[i] = (B[i-1] + B[i] + B[i+1]) / 3   for 1 <= i <= n-2
// Elements 0 and n-1 are never written.

jacobi1d:
    testq   %rdi, %rdi
    jle     .Ldone
    cmpq    $3, %rsi
    jl      .Ldone

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12              /* tsteps                    */
    movq    %rsi, %r13              /* n                         */
    movq    %rdx, %r14              /* A                         */
    movq    %rcx, %r15              /* B                         */

    leaq    -2(%r13), %rbx          /* count = n-2 interior pts  */
    movq    %rbx, %rbp
    andq    $-4, %rbp               /* vector trip count         */

    vbroadcastsd .Lthird(%rip), %ymm3
    vmovsd  .Lthird(%rip), %xmm4

.Ltstep:
    /* ---------- pass 1: A -> B ---------- */
    movq    %r14, %rsi
    movq    %r15, %rdi
    xorl    %eax, %eax
    testq   %rbp, %rbp
    je      .Lp1_tail
.Lp1_vec:
    vmovupd (%rsi,%rax,8), %ymm0            /* A[i-1 .. i+2]     */
    vmovupd 8(%rsi,%rax,8), %ymm1           /* A[i   .. i+3]     */
    vmovupd 16(%rsi,%rax,8), %ymm2          /* A[i+1 .. i+4]     */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdi,%rax,8)           /* B[i .. i+3]       */
    addq    $4, %rax
    cmpq    %rbp, %rax
    jb      .Lp1_vec
.Lp1_tail:
    cmpq    %rbx, %rax
    jae     .Lp1_end
.Lp1_scalar:
    vmovsd  (%rsi,%rax,8), %xmm0
    vaddsd  8(%rsi,%rax,8), %xmm0, %xmm0
    vaddsd  16(%rsi,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdi,%rax,8)
    addq    $1, %rax
    cmpq    %rbx, %rax
    jb      .Lp1_scalar
.Lp1_end:

    /* ---------- pass 2: B -> A ---------- */
    movq    %r15, %rsi
    movq    %r14, %rdi
    xorl    %eax, %eax
    testq   %rbp, %rbp
    je      .Lp2_tail
.Lp2_vec:
    vmovupd (%rsi,%rax,8), %ymm0
    vmovupd 8(%rsi,%rax,8), %ymm1
    vmovupd 16(%rsi,%rax,8), %ymm2
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdi,%rax,8)
    addq    $4, %rax
    cmpq    %rbp, %rax
    jb      .Lp2_vec
.Lp2_tail:
    cmpq    %rbx, %rax
    jae     .Lp2_end
.Lp2_scalar:
    vmovsd  (%rsi,%rax,8), %xmm0
    vaddsd  8(%rsi,%rax,8), %xmm0, %xmm0
    vaddsd  16(%rsi,%rax,8), %xmm0, %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdi,%rax,8)
    addq    $1, %rax
    cmpq    %rbx, %rax
    jb      .Lp2_scalar
.Lp2_end:

    subq    $1, %r12
    jne     .Ltstep

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Ldone:
    ret
    .size jacobi1d, .-jacobi1d

    .section .rodata
    .align 8
.Lthird:
    .double 0.333333333333333314829616256247
