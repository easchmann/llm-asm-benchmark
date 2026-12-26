.section .rodata
.align 8
.LC1_3:
    .quad 0x3FD5555555555555   # 1.0/3.0 as double

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Arguments:
    # rdi = tsteps
    # rsi = n
    # rdx = A
    # rcx = B
    movq    %rdi, %rbx        # tsteps
    movq    %rsi, %rbp        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # B

    # Broadcast 1/3.0 to YMM14
    vmovsd  .LC1_3(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm14

    # Outer loop over tsteps
    testq   %rbx, %rbx
    jle     .Lend_tsteps

.Louter_loop:
    # ---- First inner loop: B[i] = (A[i-1]+A[i]+A[i+1])/3 for i=1..n-2 ----
    movq    %rbp, %rax
    subq    $2, %rax          # rax = n-2 (last index to update)
    testq   %rax, %rax
    jle     .Lfirst_loop_end  # n>=3 so this won't happen, but safe

    # Vectorized part: process 4 elements per iteration (AVX2)
    movq    $1, %r8           # i = 1
    movq    %rbp, %r9
    subq    $5, %r9           # r9 = n-5 (last i for a full vector)
    cmpq    $1, %r9
    jl      .Lfirst_scalar

.Lfirst_vector_loop:
    # Load A[i-1], A[i], A[i+1] (4 doubles each)
    vmovupd (%r12,%r8,8), %ymm0        # A[i]   ... A[i+3]
    vmovupd -8(%r12,%r8,8), %ymm1      # A[i-1] ... A[i+2]
    vmovupd 8(%r12,%r8,8), %ymm2       # A[i+1] ... A[i+4]

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0       # multiply by 1/3

    vmovupd %ymm0, (%r13,%r8,8)        # store to B[i]

    addq    $4, %r8
    cmpq    %r9, %r8
    jle     .Lfirst_vector_loop

.Lfirst_scalar:
    # Scalar remainder
    cmpq    %rax, %r8
    jg      .Lfirst_loop_end

.Lfirst_scalar_loop:
    vmovsd  -8(%r12,%r8,8), %xmm0      # A[i-1]
    vaddsd  (%r12,%r8,8), %xmm0, %xmm0 # + A[i]
    vaddsd  8(%r12,%r8,8), %xmm0, %xmm0# + A[i+1]
    vmulsd  %xmm14, %xmm0, %xmm0       # * 1/3
    vmovsd  %xmm0, (%r13,%r8,8)        # B[i]
    incq    %r8
    cmpq    %rax, %r8
    jle     .Lfirst_scalar_loop

.Lfirst_loop_end:
    # ---- Second inner loop: A[i] = (B[i-1]+B[i]+B[i+1])/3 for i=1..n-2 ----
    movq    $1, %r8
    movq    %rbp, %r9
    subq    $5, %r9
    cmpq    $1, %r9
    jl      .Lsecond_scalar

.Lsecond_vector_loop:
    vmovupd (%r13,%r8,8), %ymm0        # B[i]
    vmovupd -8(%r13,%r8,8), %ymm1      # B[i-1]
    vmovupd 8(%r13,%r8,8), %ymm2       # B[i+1]

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0

    vmovupd %ymm0, (%r12,%r8,8)        # store to A[i]

    addq    $4, %r8
    cmpq    %r9, %r8
    jle     .Lsecond_vector_loop

.Lsecond_scalar:
    cmpq    %rax, %r8
    jg      .Lsecond_loop_end

.Lsecond_scalar_loop:
    vmovsd  -8(%r13,%r8,8), %xmm0
    vaddsd  (%r13,%r8,8), %xmm0, %xmm0
    vaddsd  8(%r13,%r8,8), %xmm0, %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%r8,8)
    incq    %r8
    cmpq    %rax, %r8
    jle     .Lsecond_scalar_loop

.Lsecond_loop_end:
    decq    %rbx
    jnz     .Louter_loop

.Lend_tsteps:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi1d, .-jacobi1d
