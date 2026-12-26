# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# for t in 0..tsteps-1:
#   for i in 1..n-2: B[i] = (A[i-1]+A[i]+A[i+1]) / 3
#   for i in 1..n-2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3
#
# SSE2 implementation, processing 2 doubles per iteration.

    .text
    .globl jacobi1d
    .type jacobi1d,@function

jacobi1d:
    # Save args
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8          # tsteps
    movq    %rsi, %r9          # n
    movq    %rdx, %r10         # A
    movq    %rcx, %r11         # B

    cmpq    $1, %r8
    jl      .Ldone

    # count of interior elements = n - 2
    movq    %r9, %r12
    subq    $2, %r12
    cmpq    $1, %r12
    jl      .Ldone              # n < 3 shouldn't happen, but guard

    movsd   .Lthird(%rip), %xmm15   # constant 1/3 broadcast later
    movddup .Lthird(%rip), %xmm15   # xmm15 = [1/3, 1/3]

    movq    %r8, %r15          # loop counter for tsteps

.Ltstep_loop:
    testq   %r15, %r15
    jle     .Ldone

    # ---- Step 1: compute B[1..n-2] from A ----
    movq    $1, %r13           # i = 1
    movq    %r12, %r14         # remaining count = n-2
.Lb_loop:
    cmpq    $2, %r14
    jl      .Lb_tail

    # load A[i-1..i], A[i..i+1], A[i+1..i+2] (unaligned) for 2 elements
    movq    %r13, %rax
    leaq    -8(%r10,%rax,8), %rcx   # &A[i-1]
    movupd  (%rcx), %xmm0           # A[i-1], A[i]
    movupd  8(%rcx), %xmm1          # A[i],   A[i+1]
    movupd  16(%rcx), %xmm2         # A[i+1], A[i+2]

    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    mulpd   %xmm15, %xmm0

    leaq    (%r11,%rax,8), %rdx
    movupd  %xmm0, (%rdx)           # store B[i], B[i+1]

    addq    $2, %r13
    subq    $2, %r14
    jmp     .Lb_loop

.Lb_tail:
    testq   %r14, %r14
    jz      .Lb_done
    # exactly 1 remaining
    movq    %r13, %rax
    movsd   -8(%r10,%rax,8), %xmm0
    movsd   (%r10,%rax,8), %xmm1
    movsd   8(%r10,%rax,8), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .Lthird(%rip), %xmm0
    movsd   %xmm0, (%r11,%rax,8)

.Lb_done:

    # ---- Step 2: compute A[1..n-2] from B ----
    movq    $1, %r13
    movq    %r12, %r14
.La_loop:
    cmpq    $2, %r14
    jl      .La_tail

    movq    %r13, %rax
    leaq    -8(%r11,%rax,8), %rcx   # &B[i-1]
    movupd  (%rcx), %xmm0
    movupd  8(%rcx), %xmm1
    movupd  16(%rcx), %xmm2

    addpd   %xmm1, %xmm0
    addpd   %xmm2, %xmm0
    mulpd   %xmm15, %xmm0

    leaq    (%r10,%rax,8), %rdx
    movupd  %xmm0, (%rdx)

    addq    $2, %r13
    subq    $2, %r14
    jmp     .La_loop

.La_tail:
    testq   %r14, %r14
    jz      .La_done
    movq    %r13, %rax
    movsd   -8(%r11,%rax,8), %xmm0
    movsd   (%r11,%rax,8), %xmm1
    movsd   8(%r11,%rax,8), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    mulsd   .Lthird(%rip), %xmm0
    movsd   %xmm0, (%r10,%rax,8)

.La_done:

    decq    %r15
    jmp     .Ltstep_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align 8
.Lthird:
    .double 0.3333333333333333
