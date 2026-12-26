    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Parameters (System V AMD64):
    # %rdi = n
    # %xmm0 = alpha
    # %xmm1 = beta
    # %rsi = A
    # %rdx = B
    # %rcx = tmp
    # %r8  = x
    # %r9  = y

    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load parameters
    movq    %rdi, %rbp        # rbp = n
    movq    %rsi, %rbx        # rbx = A
    movq    %rdx, %r12        # r12 = B
    movq    %rcx, %r13        # r13 = tmp
    movq    %r8,  %r14        # r14 = x
    movq    %r9,  %r15        # r15 = y

    # Save alpha and beta on stack
    subq    $32, %rsp
    movsd   %xmm0, -16(%rsp)  # alpha
    movsd   %xmm1, -24(%rsp)  # beta

    # Load alpha and beta into xmm registers for repeated use
    movsd   -16(%rsp), %xmm0   # alpha
    movsd   -24(%rsp), %xmm1   # beta

    # Row loop counter
    xorq    %rcx, %rcx        # i = 0

    # Check if n > 0
    cmpq    $0, %rbp
    jle     .Ldone

.Lrow_loop:
    # Compute base offset for current row: i * n
    movq    %rcx, %rdx
    imulq   %rbp, %rdx        # rdx = i * n

    # Pointers
    leaq    (%rbx, %rdx, 8), %rdi   # A_ptr = A + i*n
    leaq    (%r12, %rdx, 8), %rsi    # B_ptr = B + i*n
    movq    %r14, %rdx               # X_ptr = x

    # Initialize accumulators
    xorpd   %xmm2, %xmm2    # dot_A (low 2 lanes)
    xorpd   %xmm3, %xmm3    # dot_B (low 2 lanes)

    # Inner loop counter
    xorq    %rax, %rax      # j = 0

.Linner_loop:
    # Check if we can process 4 elements
    cmpq    %rbp, %rax
    jge     .Linner_done
    movq    %rbp, %r8
    subq    %rax, %r8
    cmpq    $4, %r8
    jl      .Ltail

.Linner_vec:
    # Load 4 doubles from A, B, x
    movupd  (%rdi), %xmm6           # A[j..j+3]
    movupd  (%rsi), %xmm7           # B[j..j+3]
    movupd  (%rdx), %xmm8           # x[j..j+3]

    # Compute products
    mulpd   %xmm8, %xmm6            # xmm6 = A*x
    mulpd   %xmm8, %xmm7            # xmm7 = B*x

    # Accumulate
    addpd   %xmm6, %xmm2            # dot_A += A*x
    addpd   %xmm7, %xmm3            # dot_B += B*x

    # Advance pointers
    addq    $32, %rdi
    addq    $32, %rsi
    addq    $32, %rdx
    addq    $4, %rax

    # Check if more full iterations
    cmpq    %rbp, %rax
    jl      .Linner_loop

.Linner_done:
    # Reduce accumulators
    # Reduce xmm2 (dot_A)
    movapd  %xmm2, %xmm9
    movhlps %xmm2, %xmm9
    addpd   %xmm2, %xmm9
    unpckhpd %xmm9, %xmm9
    addsd   %xmm9, %xmm9
    # xmm9[0] = dot_A

    # Reduce xmm3 (dot_B)
    movapd  %xmm3, %xmm10
    movhlps %xmm3, %xmm10
    addpd   %xmm3, %xmm10
    unpckhpd %xmm10, %xmm10
    addsd   %xmm10, %xmm10
    # xmm10[0] = dot_B

    # Store dot_A into tmp[i]
    movq    %rcx, %rdx
    salq    $3, %rdx                # rdx = i * 8
    movsd   %xmm9, (%r13, %rdx)

    # Compute y[i] = alpha * dot_A + beta * dot_B
    mulsd   %xmm0, %xmm9            # xmm9 = alpha * dot_A
    mulsd   %xmm1, %xmm10           # xmm10 = beta * dot_B
    addsd   %xmm10, %xmm9           # xmm9 = alpha*dot_A + beta*dot_B

    # Store into y[i]
    movq    %rcx, %rdx
    salq    $3, %rdx
    movsd   %xmm9, (%r15, %rdx)

    # Next row
    addq    $1, %rcx
    cmpq    %rbp, %rcx
    jl      .Lrow_loop
    jmp     .Ldone

.Ltail:
    # Handle remaining 1-3 elements
.Ltail_loop:
    cmpq    %rbp, %rax
    jge     .Linner_done

    # Load single double
    movsd   (%rdi), %xmm6
    movsd   (%rsi), %xmm7
    movsd   (%rdx), %xmm8

    # Multiply
    mulsd   %xmm8, %xmm6            # A*x
    mulsd   %xmm8, %xmm7            # B*x

    # Accumulate
    addsd   %xmm6, %xmm2
    addsd   %xmm7, %xmm3

    # Advance
    addq    $8, %rdi
    addq    $8, %rsi
    addq    $8, %rdx
    addq    $1, %rax

    # Check if more tail elements
    cmpq    %rbp, %rax
    jl      .Ltail_loop

.Ldone:
    # Epilogue
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
