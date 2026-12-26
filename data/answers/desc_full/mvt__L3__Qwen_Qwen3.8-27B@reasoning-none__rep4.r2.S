    .text
    .globl mvt
    .type mvt, @function

mvt:
    # void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
    # System V x86-64 calling convention:
    #   %rdi = n
    #   %rsi = x1
    #   %rdx = x2
    #   %rcx = y_1
    #   %r8  = y_2
    #   %r9  = A
    
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save arguments to callee-saved registers
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x1
    movq    %rdx, %r14      # r14 = x2
    movq    %rcx, %r15      # r15 = y_1
    movq    %r8, %rbx       # rbx = y_2
    movq    %r9, %r11       # r11 = A (using r11 as a scratch, but we need to save it... 
                            # Actually, let's use a local variable or just keep A in a register we manage)
    
    # Wait, r11 is a caller-saved register in x86-64, so we can use it freely.
    # Let's save A in a local or just use r11 as scratch. But we need A throughout.
    # Let me reorganize. I'll store A in a local variable on the stack or in another callee-saved reg.
    # Let's use %r10 for A since it's callee-saved? No, r10 is also callee-saved (rbp, rbx, r12-r15).
    # Actually, the callee-saved registers are: rbp, rbx, r12, r13, r14, r15.
    # I already pushed rbp, rbx, r12, r13, r14, r15.
    # Let me store A in a local stack variable.
    
    # Let's redo this more carefully.
    
    # Actually, I can just keep A in a scratch register and be careful, or store it on stack.
    # Let's store A on the stack to be safe.
    
    # I already saved r9 to r11 above, but r11 is caller-saved so that's fine for temporary use.
    # But I need A for the whole function. Let me store it in a local.
    
    # Let me restart with a cleaner approach.

    # Pop back up and start over with better register management
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x1
    movq    %rdx, %r14      # r14 = x2
    movq    %rcx, %r15      # r15 = y_1
    movq    %r8, %rbx       # rbx = y_2
    movq    %r9, -8(%rbp)   # A saved on stack
    
    # Check if n >= 1
    cmpq    $0, %r12
    jle     .Ldone
    
    # We need to compute:
    # x1[i] += sum_j A[i][j] * y1[j]   for i = 0..n-1
    # x2[j] += sum_i A[i][j] * y2[i]   for j = 0..n-1
    
    # Loop over rows i from 0 to n-1
    movq    $0, %rax        # i = 0
    
.Louter:
    cmpq    %r12, %rax
    jge     .Ldone_outer
    
    # Compute A_row = A + i*n
    movq    %rax, %rcx
    imulq   %r12, %rcx      # rcx = i * n
    movq    -8(%rbp), %rdx  # rdx = A
    leaq    (%rdx, %rcx, 8), %r11   # r11 = &A[i][0]
    
    # Compute dot product: sum_j A[i][j] * y1[j]
    movq    $0, %r10        # j = 0
    xorpd   %xmm5, %xmm5    # accumulator for dot product = 0.0

.Linner_x1:
    cmpq    %r12, %r10
    jge     .Linner_x1_done
    
    # Load A[i][j]
    movq    %r10, %r9
    leaq    (%r11, %r9, 8), %r8   # r8 = &A[i][j]
    movsd   (%r8), %xmm6
    
    # Load y1[j]
    leaq    (%r15, %r10, 8), %r8  # r8 = &y1[j]
    movsd   (%r8), %xmm7
    
    # Multiply and add
    mulsd   %xmm7, %xmm6
    addsd   %xmm6, %xmm5
    
    incq    %r10
    jmp     .Linner_x1

.Linner_x1_done:
    # Add dot product to x1[i]
    leaq    (%r13, %rax, 8), %r8  # r8 = &x1[i]
    movsd   (%r8), %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%r8)
    
    # For x2: x2[j] += A[i][j] * y2[i] for all j
    # y2[i] is a constant for this row
    leaq    (%rbx, %rax, 8), %r8  # r8 = &y2[i]
    movsd   (%r8), %xmm4          # xmm4 = y2[i]
    
    # j loop for x2
    movq    $0, %r10        # j = 0
    
.Linner_x2:
    cmpq    %r12, %r10
    jge     .Linner_x2_done
    
    # A[i][j] * y2[i]
    movq    %r10, %r9
    leaq    (%r11, %r9, 8), %r8   # r8 = &A[i][j]
    movsd   (%r8), %xmm6
    
    mulsd   %xmm4, %xmm6          # xmm6 = A[i][j] * y2[i]
    
    # x2[j] += xmm6
    leaq    (%r14, %r10, 8), %r9  # r9 = &x2[j]
    movsd   (%r9), %xmm7
    addsd   %xmm6, %xmm7
    movsd   %xmm7, (%r9)
    
    incq    %r10
    jmp     .Linner_x2

.Linner_x2_done:
    # Next row
    incq    %rax
    jmp     .Louter

.Ldone_outer:
    jmp     .Ldone

.Ldone:
    # Restore registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mvt, .-mvt
