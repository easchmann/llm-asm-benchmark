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
    
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    
    # Save the arguments
    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = x1
    movq    %rdx, %r14      # r14 = x2
    movq    %rcx, %r15      # r15 = y_1
    movq    %r8, %rbx       # rbx = y_2
    movq    %r9, %r14       # Wait, I already used r14. Let me re-allocate.
    
    # Let me redo the register allocation:
    # r12 = n
    # r13 = x1
    # r14 = x2  
    # r15 = y_1
    # rbx = y_2
    # r14 = A  -- conflict! x2 is also in r14
    
    # Let me use different registers:
    # r12 = n
    # r13 = x1
    # r14 = x2
    # r15 = y_1
    # rbx = y_2
    # Need a register for A. Let's use r14 for x2 and find another for A.
    # Actually, let me reload from stack or use another register.
    
    # I already pushed r12-r15 and rbx. Let me save A somewhere else.
    # I'll just use the stack to save A, or reload it.
    # Actually, I can just use one of the callee-saved registers I already saved.
    # Let me redo: I'll save r12, r13, r14, r15, rbx, and use r14 for x2, and put A in... 
    # I have 6 arguments: n, x1, x2, y1, y2, A
    # Callee-saved: rbx, r12, r13, r14, r15, rbp
    # I'm using rbp as frame pointer.
    # So I have rbx, r12, r13, r14, r15 = 5 registers. Need 6 values.
    # Let me put one on the stack.
    
    # Let me restart the register allocation properly.
    # I already pushed rbp, rbx, r12, r13, r14, r15.
    # Let me just re-save properly.
    
    # Actually, I already moved things. Let me just re-do from scratch within the function.
    # The arguments are still in their original registers since I haven't clobbered them yet
    # (well, I did some movs but they were copies). Let me just reload from the original registers
    # which I haven't destroyed. Actually I did movq %rdi, %r12 etc. but the originals are still intact
    # until I clobber them. Let me just use them directly.
    
    # Original arguments:
    # %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
    # These are all still intact since I only did push and mov to other regs.
    # Wait, I did: movq %rdx, %r14 and then tried movq %r9, %r14 which would clobber. 
    # But I only wrote one line: movq %r9, %r14  -- no wait, I didn't execute that, I was just writing.
    # In the actual code above, I only have:
    # movq %rdi, %r12
    # movq %rsi, %r13
    # movq %rdx, %r14
    # movq %rcx, %r15
    # movq %r8, %rbx
    # And I did NOT yet do movq %r9, %r14 (that was just a comment/mistake in my thinking)
    
    # So currently: r12=n, r13=x1, r14=x2, r15=y1, rbx=y2, and A is still in %r9.
    # But %r9 is a caller-saved register. I need to save it since I'll clobber it.
    # Let me save A to the stack.
    
    movq    %r9, -8(%rbp)   # Save A on stack
    
    # Now let's check if n >= 1 (guaranteed, but let's handle n=0 just in case)
    cmpq    $0, %r12
    jle     .Ldone
    
    # We need to compute:
    # x1[i] += sum_j A[i][j] * y1[j]   for i = 0..n-1
    # x2[j] += sum_i A[i][j] * y2[i]   for j = 0..n-1
    # Note: x2[j] = sum_i A[i][j] * y2[i] = (A^T * y2)[j]
    
    # Strategy: Loop over rows i from 0 to n-1.
    # For each row i:
    #   dot_product = sum_j A[i][j] * y1[j]
    #   x1[i] += dot_product
    #   For each j: x2[j] += A[i][j] * y2[i]
    
    # This is O(n^2) for both, which is what's required.
    
    # Let's use a simple loop.
    # i loop: i = 0 to n-1
    
    movq    $0, %rax        # i = 0
    
.Louter:
    cmpq    %r12, %rax
    jge     .Ldone_outer
    
    # For row i, base pointer to A[i] = A + i*n
    # Let's compute A_row = A + i*n
    movq    %rax, %rcx
    imulq   %r12, %rcx      # rcx = i * n
    movq    -8(%rbp), %rdx  # rdx = A
    leaq    (%rdx, %rcx), %r11   # r11 = &A[i]
    
    # Compute dot product: sum_j A[i][j] * y1[j]
    # j loop: j = 0 to n-1
    movq    $0, %r10        # j = 0
    movsd   $0.0, %xmm5     # accumulator for dot product (x1 contribution)
    
.Linner_x1:
    cmpq    %r12, %r10
    jge     .Linner_x1_done
    
    # Load A[i][j] = *(r11 + j*8)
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
    
    # Now for x2: x2[j] += A[i][j] * y2[i] for all j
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
