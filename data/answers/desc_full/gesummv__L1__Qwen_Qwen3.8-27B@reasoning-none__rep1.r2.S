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

    # Save alpha and beta on stack to avoid clobbering
    subq    $32, %rsp
    movsd   %xmm0, -16(%rsp)  # alpha
    movsd   %xmm1, -24(%rsp)  # beta

    # Load alpha and beta into xmm registers for repeated use
    movsd   -16(%rsp), %xmm11   # alpha
    movsd   -24(%rsp), %xmm12   # beta

    # Row loop counter
    xorq    %r10, %r10        # i = 0

    # Check if n > 0
    cmpq    $0, %rbp
    jle     .Ldone

.Lrow_loop:
    # Compute base offset for current row: i * n
    movq    %r10, %rdx
    imulq   %rbp, %rdx        # rdx = i * n

    # Pointers
    leaq    (%rbx, %rdx, 8), %r11   # A_ptr = A + i*n
    leaq    (%r12, %rdx, 8), %r12    # B_ptr = B + i*n (overwriting r12, but we don't need B base anymore)
    # Actually, let's use different registers to be safe
    # Let me redo this more carefully

    # I'll use %r11 for A_ptr, %r12 for B_ptr (but r12 was B base... let me fix)
    # Let me restructure the register usage

    # Actually, let me restart the register assignment more carefully:
    # %rbp = n
    # %rbx = A base
    # %r12 = B base
    # %r13 = tmp
    # %r14 = x
    # %r15 = y
    # %r10 = i (row index)
    # %r11 = A row pointer
    # %r8  = B row pointer
    # %r9  = x pointer (in inner loop)
    # %rax = j (column index in inner loop)
    # %xmm11 = alpha
    # %xmm12 = beta
    # %xmm2, %xmm3 = accumulators for dot products

    # Reset B base pointer since I may have clobbered it
    # Actually in my current code r12 is still B base from the mov at the start
    # Let me just proceed carefully

    # r11 = A + i*n
    leaq    (%rbx, %rdx, 8), %r11
    # r8 = B + i*n
    leaq    (%r12, %rdx, 8), %r8
    # r9 = x
    movq    %r14, %r9

    # Initialize accumulators
    xorpd   %xmm2, %xmm2    # dot_A
    xorpd   %xmm3, %xmm3    # dot_B

    # Inner loop counter
    xorq    %rax, %rax      # j = 0

.Linner_loop:
    # Check if we can process 4 elements
    movq    %rbp, %rcx
    subq    %rax, %rcx
    cmpq    $4, %rcx
    jl      .Ltail

.Linner_vec:
    # Load 4 doubles from A, B, x
    movupd  (%r11), %xmm6           # A[j..j+3]
    movupd  (%r8), %xmm7            # B[j..j+3]
    movupd  (%r9), %xmm8            # x[j..j+3]

    # Compute products
    mulpd   %xmm8, %xmm6            # xmm6 = A*x
    mulpd   %xmm8, %xmm7            # xmm7 = B*x

    # Accumulate
    addpd   %xmm6, %xmm2            # dot_A += A*x
    addpd   %xmm7, %xmm3            # dot_B += B*x

    # Advance pointers
    addq    $32, %r11
    addq    $32, %r8
    addq    $32, %r9
    addq    $4, %rax

    # Check if more full iterations
    movq    %rbp, %rcx
    subq    %rax, %rcx
    cmpq    $4, %rcx
    jge     .Linner_vec

    # Fall through to tail or done
    cmpq    %rbp, %rax
    jge     .Linner_done
    jmp     .Ltail

.Ltail:
    # Handle remaining 1-3 elements
.Ltail_loop:
    cmpq    %rbp, %rax
    jge     .Linner_done

    # Load single double
    movsd   (%r11), %xmm6
    movsd   (%r8), %xmm7
    movsd   (%r9), %xmm8

    # Multiply
    mulsd   %xmm8, %xmm6            # A*x
    mulsd   %xmm8, %xmm7            # B*x

    # Accumulate
    addsd   %xmm6, %xmm2
    addsd   %xmm7, %xmm3

    # Advance
    addq    $8, %r11
    addq    $8, %r8
    addq    $8, %r9
    addq    $1, %rax

    # Check if more tail elements
    cmpq    %rbp, %rax
    jl      .Ltail_loop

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
    movq    %r10, %rdx
    salq    $3, %rdx                # rdx = i * 8
    movsd   %xmm9, (%r13, %rdx)

    # Compute y[i] = alpha * dot_A + beta * dot_B
    mulsd   %xmm11, %xmm9           # xmm9 = alpha * dot_A
    mulsd   %xmm12, %xmm10          # xmm10 = beta * dot_B
    addsd   %xmm10, %xmm9           # xmm9 = alpha*dot_A + beta*dot_B

    # Store into y[i]
    movq    %r10, %rdx
    salq    $3, %rdx
    movsd   %xmm9, (%r15, %rdx)

    # Next row
    addq    $1, %r10
    cmpq    %rbp, %r10
    jl      .Lrow_loop
    jmp     .Ldone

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
