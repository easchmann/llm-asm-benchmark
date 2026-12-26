    .text
    .globl gesummv
    .type  gesummv, @function

gesummv:
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %r11
    pushq   %r10
    pushq   %rbx

    # Save callee-saved XMM registers (xmm6, xmm7)
    movsd   %xmm6, 56(%rsp)
    movsd   %xmm7, 64(%rsp)

    # Move arguments to callee-saved registers
    movq    %rdi, %r12                # n
    movsd   %xmm0, %xmm6              # alpha
    movsd   %xmm1, %xmm7              # beta
    movq    %rsi, %r11                # A_base
    movq    %rdx, %r10                # B_base
    movq    %rcx, %rbx                # tmp_ptr (will increment)
    movq    %r8,  %r15                # x_base
    movq    %r9,  %r13                # y_ptr (will increment)

    # Check if n < 1 (should not happen per spec, but safe)
    cmpq    $1, %r12
    jb      .Lexit

    movq    $0, %r14                  # i = 0

.Louter:
    cmpq    %r14, %r12
    jae     .Lexit

    # Calculate offset = i * n * 8
    movq    %r14, %rax
    imulq   %r12, %rax                # rax = i * n
    shlq    $3, %rax                  # rax = i * n * 8

    # Calculate current row pointers
    leaq    (%r11,%rax), %rcx         # A_row_ptr
    leaq    (%r10,%rax), %rdi         # B_row_ptr
    movq    %r15, %r8                 # x_row_ptr

    # Initialize accumulators
    vxorpd  %ymm2, %ymm2, %ymm2       # acc_a (vector)
    vxorpd  %ymm3, %ymm3, %ymm3       # acc_b (vector)
    vxorpd  %xmm4, %xmm4, %xmm4       # scalar_acc_a
    vxorpd  %xmm5, %xmm5, %xmm5       # scalar_acc_b

    movq    %r12, %rax                # remaining = n

.Linner_vec:
    cmpq    $4, %rax
    jb      .Linner_scalar

    subq    $4, %rax

    # Load x[0..3]
    vmovupd (%r8), %ymm1
    addq    $32, %r8

    # Process A
    vmovupd (%rcx), %ymm0
    addq    $32, %rcx
    vmulpd  %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm2, %ymm2

    # Process B
    vmovupd (%rdi), %ymm0
    addq    $32, %rdi
    vmulpd  %ymm1, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3

    jmp     .Linner_vec

.Linner_scalar:
    test    %rax, %rax
    je      .Lfinalize

.Linner_scalar_loop:
    decq    %rax

    # Load x[j]
    movsd   (%r8), %xmm1
    addq    $8, %r8

    # Load A[j] and multiply
    movsd   (%rcx), %xmm0
    addq    $8, %rcx
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4

    # Load B[j] and multiply
    movsd   (%rdi), %xmm0
    addq    $8, %rdi
    vmulsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm0, %xmm5, %xmm5

    test    %rax, %rax
    jnz     .Linner_scalar_loop

.Lfinalize:
    # Reduce acc_a (ymm2) to scalar
    # We need to sum the 4 elements in ymm2
    # vhaddpd ymm2, ymm2, ymm2 -> [a+b, c+d, a+b, c+d]
    # vhaddpd ymm2, ymm2, ymm2 -> [a+b+c+d, ...]
    vhaddpd %ymm2, %ymm2, %ymm2
    vhaddpd %ymm2, %ymm2, %ymm2
    vextractf128 $0, %ymm2, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0       # total_a in xmm0

    # Reduce acc_b (ymm3) to scalar
    vhaddpd %ymm3, %ymm3, %ymm3
    vhaddpd %ymm3, %ymm3, %ymm3
    vextractf128 $0, %ymm3, %xmm1
    vaddsd  %xmm5, %xmm1, %xmm1       # total_b in xmm1

    # tmp[i] = total_a
    movsd   %xmm0, (%rbx)
    addq    $8, %rbx

    # y[i] = alpha * total_a + beta * total_b
    vmulsd  %xmm6, %xmm0, %xmm0       # alpha * total_a
    vmulsd  %xmm7, %xmm1, %xmm1       # beta * total_b
    vaddsd  %xmm1, %xmm0, %xmm0
    movsd   %xmm0, (%r13)
    addq    $8, %r13

    # Increment outer counter
    addq    $1, %r14
    jmp     .Louter

.Lexit:
    # Restore callee-saved XMM
    movsd   56(%rsp), %xmm6
    movsd   64(%rsp), %xmm7

    # Restore callee-saved GP registers
    popq    %rbx
    popq    %r10
    popq    %r11
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    ret

    .size gesummv, .-gesummv
