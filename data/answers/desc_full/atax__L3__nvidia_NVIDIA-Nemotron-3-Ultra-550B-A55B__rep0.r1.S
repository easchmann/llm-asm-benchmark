.section .text
.globl atax
.type atax, @function
atax:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Preserve arguments in callee-saved registers
    movq    %rdi, %rbx        # m
    movq    %rsi, %rbp        # n
    movq    %rdx, %r12        # A
    movq    %rcx, %r13        # x
    movq    %r8,  %r14        # y
    movq    %r9,  %r15        # tmp

    # ------------------------------------------------------------
    # Step 1: tmp = A * x
    # ------------------------------------------------------------
    xorq    %rax, %rax        # i = 0
.Lrow_loop:
    cmpq    %rax, %rbx
    jge     .Lrow_loop_end

    # Compute pointer to row i: A + i * n * 8
    movq    %rax, %rdi
    imulq   %rbp, %rdi        # rdi = i * n
    shlq    $3, %rdi          # *8
    leaq    (%r12,%rdi), %rsi # rsi = &A[i][0]

    # Vectorized dot product accumulator
    vxorpd  %ymm0, %ymm0, %ymm0

    xorq    %rcx, %rcx        # j = 0
.Ldot_vec_loop:
    # Check if at least 4 elements remain
    leaq    4(%rcx), %rdi
    cmpq    %rbp, %rdi
    jg      .Ldot_vec_loop_end

    vmovupd (%rsi,%rcx,8), %ymm1      # load 4 elements of A row
    vmovupd (%r13,%rcx,8), %ymm2      # load 4 elements of x
    vmulpd  %ymm1, %ymm2, %ymm3       # multiply
    vaddpd  %ymm3, %ymm0, %ymm0       # accumulate

    addq    $4, %rcx
    jmp     .Ldot_vec_loop

.Ldot_vec_loop_end:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    movsd   %xmm0, %xmm1               # scalar sum in xmm1

    # Remainder loop
.Ldot_scalar_loop:
    cmpq    %rcx, %rbp
    jge     .Ldot_scalar_end

    movsd   (%rsi,%rcx,8), %xmm2
    mulsd   (%r13,%rcx,8), %xmm2
    addsd   %xmm2, %xmm1
    incq    %rcx
    jmp     .Ldot_scalar_loop

.Ldot_scalar_end:
    # Store result to tmp[i]
    movsd   %xmm1, (%r15,%rax,8)

    incq    %rax
    jmp     .Lrow_loop

.Lrow_loop_end:

    # ------------------------------------------------------------
    # Step 2: Initialize y to zero
    # ------------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax
.Linit_y_vec:
    # Check if at least 4 elements remain
    leaq    4(%rax), %rcx
    cmpq    %rbp, %rcx
    jg      .Linit_y_vec_end
    vmovupd %ymm0, (%r14,%rax,8)
    addq    $4, %rax
    jmp     .Linit_y_vec

.Linit_y_vec_end:
.Linit_y_scalar:
    cmpq    %rax, %rbp
    jge     .Linit_y_end
    movq    $0, (%r14,%rax,8)
    incq    %rax
    jmp     .Linit_y_scalar

.Linit_y_end:

    # ------------------------------------------------------------
    # Step 3: y = A^T * tmp  (rank-1 updates)
    # ------------------------------------------------------------
    xorq    %rax, %rax        # i = 0
.Louter_loop:
    cmpq    %rax, %rbx
    jge     .Louter_loop_end

    # Broadcast tmp[i] to ymm1
    vbroadcastsd (%r15,%rax,8), %ymm1

    # Compute pointer to row i
    movq    %rax, %rdi
    imulq   %rbp, %rdi
    shlq    $3, %rdi
    leaq    (%r12,%rdi), %rsi   # rsi = &A[i][0]

    xorq    %rcx, %rcx        # j = 0
.Linner_vec_loop:
    # Check if at least 4 elements remain
    leaq    4(%rcx), %rdi
    cmpq    %rbp, %rdi
    jg      .Linner_vec_loop_end

    vmovupd (%rsi,%rcx,8), %ymm2      # load A[i][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm3       # multiply by tmp[i]
    vmovupd (%r14,%rcx,8), %ymm4      # load y[j..j+3]
    vaddpd  %ymm3, %ymm4, %ymm4       # accumulate
    vmovupd %ymm4, (%r14,%rcx,8)      # store back

    addq    $4, %rcx
    jmp     .Linner_vec_loop

.Linner_vec_loop_end:
    # Scalar remainder
.Linner_scalar_loop:
    cmpq    %rcx, %rbp
    jge     .Linner_scalar_end

    movsd   (%rsi,%rcx,8), %xmm2
    mulsd   (%r15,%rax,8), %xmm2
    addsd   (%r14,%rcx,8), %xmm2
    movsd   %xmm2, (%r14,%rcx,8)
    incq    %rcx
    jmp     .Linner_scalar_loop

.Linner_scalar_end:
    incq    %rax
    jmp     .Louter_loop

.Louter_loop_end:

    # Restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size atax, .-atax
