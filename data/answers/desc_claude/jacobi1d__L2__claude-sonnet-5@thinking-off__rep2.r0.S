# void jacobi1d(long tsteps, long n, double *A, double *B)
#
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Each step:
#   for i in 1..n-2: B[i] = (A[i-1]+A[i]+A[i+1]) / 3
#   for i in 1..n-2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3
#
# Boundaries (index 0 and n-1) are never written.

.section .text
.globl jacobi1d
.type jacobi1d,@function
jacobi1d:
    # Save args
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r8          # r8 = tsteps
    movq    %rsi, %r9          # r9 = n
    movq    %rdx, %r12         # r12 = A
    movq    %rcx, %r13         # r13 = B

    cmpq    $1, %r8
    jl      .Ldone

    # count of interior elements = n - 2
    movq    %r9, %r14
    subq    $2, %r14
    cmpq    $1, %r14
    jl      .Ldone              # n-2 < 1 means nothing to do (n<3 shouldn't happen but be safe)

    movq    $0x3FD5555555555555, %r15   # bit pattern of 1.0/3.0
    movq    %r15, -8(%rsp)
    # We'll broadcast this constant with vbroadcastsd from memory. But stack
    # usage with pushq above complicates offsets; use a dedicated local slot.
    # Reserve 8 bytes below current rsp safely by using red zone after sub.
    subq    $8, %rsp
    movq    %r15, (%rsp)
    vbroadcastsd (%rsp), %ymm15   # ymm15 = {1/3, 1/3, 1/3, 1/3}
    vbroadcastsd (%rsp), %xmm14   # xmm14 = {1/3, 1/3} (for scalar tail use low lane)

    movq    %r8, %rbx           # rbx = tsteps counter

.Lstep_loop:
    testq   %rbx, %rbx
    jz      .Ldone

    # ---- Phase 1: B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1..n-2 ----
    movq    $1, %r10             # i = 1
    movq    %r14, %r11           # remaining count = n-2
    cmpq    $1, %r14
    jl      .Lphase1_done

.Lphase1_vec:
    cmpq    $4, %r11
    jl      .Lphase1_scalar
    # load A[i-1..i+2] (4 doubles starting at i-1) unaligned
    leaq    -8(%r12,%r10,8), %rax   # address of A[i-1]
    vmovupd (%rax), %ymm0            # A[i-1], A[i], A[i+1], A[i+2]
    vmovupd 8(%rax), %ymm1           # A[i],   A[i+1], A[i+2], A[i+3]
    vmovupd 16(%rax), %ymm2          # A[i+1], A[i+2], A[i+3], A[i+4]
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    leaq    (%r13,%r10,8), %rax
    vmovupd %ymm3, (%rax)
    addq    $4, %r10
    subq    $4, %r11
    jmp     .Lphase1_vec

.Lphase1_scalar:
    testq   %r11, %r11
    jz      .Lphase1_done
    movsd   -8(%r12,%r10,8), %xmm0
    addsd   (%r12,%r10,8), %xmm0
    addsd   8(%r12,%r10,8), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   %xmm0, (%r13,%r10,8)
    incq    %r10
    decq    %r11
    jmp     .Lphase1_scalar

.Lphase1_done:

    # ---- Phase 2: A[i] = (B[i-1]+B[i]+B[i+1])/3 for i=1..n-2 ----
    movq    $1, %r10
    movq    %r14, %r11
    cmpq    $1, %r14
    jl      .Lphase2_done

.Lphase2_vec:
    cmpq    $4, %r11
    jl      .Lphase2_scalar
    leaq    -8(%r13,%r10,8), %rax
    vmovupd (%rax), %ymm0
    vmovupd 8(%rax), %ymm1
    vmovupd 16(%rax), %ymm2
    vaddpd  %ymm0, %ymm1, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    leaq    (%r12,%r10,8), %rax
    vmovupd %ymm3, (%rax)
    addq    $4, %r10
    subq    $4, %r11
    jmp     .Lphase2_vec

.Lphase2_scalar:
    testq   %r11, %r11
    jz      .Lphase2_done
    movsd   -8(%r13,%r10,8), %xmm0
    addsd   (%r13,%r10,8), %xmm0
    addsd   8(%r13,%r10,8), %xmm0
    mulsd   %xmm14, %xmm0
    movsd   %xmm0, (%r12,%r10,8)
    incq    %r10
    decq    %r11
    jmp     .Lphase2_scalar

.Lphase2_done:

    decq    %rbx
    jmp     .Lstep_loop

.Ldone:
    # restore stack if we allocated it
    # Check if we ever subq'd $8 from rsp; to keep this simple and correct,
    # always balance it: we only subtract once total before entering loop
    # region. We'll use a flag via comparing r8 (tsteps) >=1 originally.
    cmpq    $1, %rdi
    jl      .Lno_stack_adjust
    addq    $8, %rsp
.Lno_stack_adjust:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    retq
.size jacobi1d, .-jacobi1d
