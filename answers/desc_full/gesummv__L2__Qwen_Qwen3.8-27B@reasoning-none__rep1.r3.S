# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
#
# System V x86-64 calling convention:
#   %rdi = n
#   %rsi = alpha (as double bits in low 64 bits)
#   %rdx = beta  (as double bits in low 64 bits)
#   %rcx = A
#   %r8  = B
#   %r9  = tmp
#   %rsp+8  = x
#   %rsp+16 = y

    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # After 6 pushes, rsp is down by 48 bytes
    # x was at original rsp+8, now at rsp+56
    # y was at original rsp+16, now at rsp+64
    movq    56(%rsp), %r14     # r14 = x
    movq    64(%rsp), %r15     # r15 = y

    # rdi = n, rsi = alpha bits, rdx = beta bits, rcx = A, r8 = B, r9 = tmp
    movq    %rdi, %r12         # r12 = n

    # Load alpha and beta into XMM registers
    # rsi and rdx contain the bit pattern of the doubles.
    # We can use movq to move them into xmm registers.
    movq    %rsi, %xmm0        # xmm0 = alpha
    movq    %rdx, %xmm1        # xmm1 = beta

    # If n == 0, we can return early
    cmpq    $0, %r12
    je      .Lend

    # Loop over rows i = 0 to n-1
    xorq    %r13, %r13         # r13 = i (row index)

.Lrow_loop:
    cmpq    %r12, %r13
    jge     .Lend

    # Compute offset = i * n * 8 (byte offset)
    movq    %r12, %rax
    imulq   %r13, %rax         # rax = i * n
    leaq    (%rax, %rax, 4), %rax   # rax = i * n * 5
    leaq    (%rax, %rax, 4), %rax   # rax = i * n * 25... wait that's wrong

    # Let me redo this: i * n * 8
    # i*n is in rax already after imul
    # We need rax = i * n * 8
    # Use leaq with scaling: (rax, rax, 7) gives 8*rax
    # But the previous attempt failed because of syntax. Let me use a different approach.
    
    # Actually, let me just multiply by 8 using imul or shift
    # rax = i * n (from the imul above)
    # rax = rax * 8
    movq    %r12, %rax
    imulq   %r13, %rax         # rax = i * n
    shlq    $3, %rax            # rax = i * n * 8

    # Pointers to row i of A and B
    leaq    (%rcx, %rax), %rbx    # rbx = &A[i][0]
    leaq    (%r8, %rax), %r10     # r10 = &B[i][0]

    # Set up x pointer for this row
    movq    %r14, %r11         # r11 = x + 0

    # Reset accumulators
    xorps   %xmm2, %xmm2       # sum_A = 0.0
    xorps   %xmm3, %xmm3       # sum_B = 0.0

    # Inner loop over columns j
    xorq    %r9, %r9           # r9 = j (column index)

.Lcol_loop:
    cmpq    %r12, %r9
    jge     .Lcol_done

    # Load A[i][j], B[i][j], x[j]
    movsd   (%rbx), %xmm4      # xmm4 = A[i][j]
    movsd   (%r10), %xmm5      # xmm5 = B[i][j]
    movsd   (%r11), %xmm6      # xmm6 = x[j]

    # sum_A += A[i][j] * x[j]
    mulsd   %xmm6, %xmm4       # xmm4 = A[i][j] * x[j]
    addsd   %xmm4, %xmm2       # xmm2 += xmm4

    # sum_B += B[i][j] * x[j]
    mulsd   %xmm6, %xmm5       # xmm5 = B[i][j] * x[j]
    addsd   %xmm5, %xmm3       # xmm3 += xmm5

    # Advance pointers
    addq    $8, %rbx
    addq    $8, %r10
    addq    $8, %r11

    incq    %r9
    jmp     .Lcol_loop

.Lcol_done:
    # Compute y[i] = alpha * sum_A + beta * sum_B
    mulsd   %xmm0, %xmm2       # xmm2 = alpha * sum_A
    mulsd   %xmm1, %xmm3       # xmm3 = beta * sum_B
    addsd   %xmm2, %xmm3       # xmm3 = alpha*sum_A + beta*sum_B

    # Store to y[i] at y + i * 8
    movq    %r13, %rax
    shll    $3, %eax
    leaq    (%r15, %rax), %rax
    movsd   %xmm3, (%rax)

    # Next row
    incq    %r13
    jmp     .Lrow_loop

.Lend:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
