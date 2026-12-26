# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
# 
# System V x86-64 calling convention:
#   %rdi = n
#   %rsi = alpha
#   %rdx = beta
#   %rcx = A
#   %r8  = B
#   %r9  = tmp
#   %rsp+8  = x
#   %rsp+16 = y

    .globl gesummv
    .type gesummv, @function

gesummv:
    # Save callee-saved registers we'll use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load x and y pointers from stack
    # After 6 pushes, rsp moved down by 48 bytes
    # x was at original rsp+8, now at rsp+48+8 = rsp+56
    # y was at original rsp+16, now at rsp+48+16 = rsp+64
    
    movq    56(%rsp), %r14     # r14 = x (original x pointer)
    movq    64(%rsp), %r15     # r15 = y
    
    # Arguments:
    # rdi = n
    # rsi = alpha (double in lower 64 bits)
    # rdx = beta (double in lower 64 bits)
    # rcx = A
    # r8  = B
    # r9  = tmp
    # r14 = x (original pointer)
    # r15 = y
    
    # Save n to r12
    movq    %rdi, %r12
    
    # Load alpha and beta into XMM registers
    movq    %rsi, %xmm0        # xmm0 = alpha
    movq    %rdx, %xmm1        # xmm1 = beta

    # Check if n == 0
    cmpq    $0, %r12
    je      .Ldone

    # Loop over rows i = 0 to n-1
    xorq    %r13, %r13         # r13 = i (row index)

.Lrow_loop:
    # Check if i >= n
    cmpq    %r12, %r13
    jge     .Ldone

    # Compute offset = i * n
    movq    %r12, %rax
    imulq   %r13, %rax         # rax = i * n
    
    # Pointers to row i of A and B
    leaq    (%rcx, %rax, 8), %rbx    # rbx = A + i*n*8 (start of row i of A)
    leaq    (%r8, %rax, 8), %r10     # r10 = B + i*n*8 (start of row i of B)
    
    # Set up x pointer for this row
    movq    %r14, %r11         # r11 = current x pointer (starts at original x)
    
    # Reset accumulators
    xorps   %xmm2, %xmm2       # sum_A = 0
    xorps   %xmm3, %xmm3       # sum_B = 0
    
    # Inner loop over columns j
    xorq    %r9, %r9           # r9 = j (column index) - reusing r9 since tmp pointer isn't needed in inner loop
    
.Lcol_loop:
    cmpq    %r12, %r9
    jge     .Lcol_done
    
    # Load A[i][j], B[i][j], x[j]
    movsd   (%rbx), %xmm4      # xmm4 = A[i][j]
    movsd   (%r10), %xmm5      # xmm5 = B[i][j]
    movsd   (%r11), %xmm6      # xmm6 = x[j]
    
    # sum_A += A[i][j] * x[j]
    # sum_B += B[i][j] * x[j]
    mulsd   %xmm6, %xmm4       # xmm4 = A[i][j] * x[j]
    mulsd   %xmm6, %xmm5       # xmm5 = B[i][j] * x[j]
    addsd   %xmm4, %xmm2       # sum_A += A[i][j] * x[j]
    addsd   %xmm5, %xmm3       # sum_B += B[i][j] * x[j]
    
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
    addsd   %xmm2, %xmm3       # xmm3 = alpha * sum_A + beta * sum_B
    
    # Store to y[i] at y + i * 8
    leaq    (%r15, %r13, 8), %rax
    movsd   %xmm3, (%rax)
    
    # Next row
    incq    %r13
    jmp     .Lrow_loop

.Ldone:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gesummv, .-gesummv
