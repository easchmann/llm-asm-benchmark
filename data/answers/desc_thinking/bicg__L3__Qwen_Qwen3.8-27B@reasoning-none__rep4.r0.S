    .text
    .globl bicg
    .type bicg, @function

bicg:
    # System V AMD64 ABI:
    # rdi = m
    # rsi = n
    # rdx = A (row-major n x m)
    # rcx = s (output, m elements)
    # r8  = q (output, n elements)
    # r9  = p (input, m elements)
    # [rsp+8] = r (input, n elements)

    # Save callee-saved registers if we use them.
    # We'll use: rdi, rsi, rdx, rcx, r8, r9, rsp, rax, r10, r11, r12, r13, r14, r15
    # Callee-saved: rbx, rbp, r12, r13, r14, r15
    # Let's save the ones we clobber.

    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %rbp
    
    movq    16(%rsp), %r11       # r11 = r pointer (offset by 5 pushed regs)
    # Wait, let me recount. After 5 pushes:
    # [rsp]   = r15
    # [rsp+8] = r14
    # [rsp+16]= r13
    # [rsp+24]= r12
    # [rsp+32]= rbx
    # [rsp+40]= rbp
    # [rsp+48]= return address
    # [rsp+56]= r (the 7th arg)
    
    movq    48(%rsp), %r11       # r11 = r pointer
    
    # Save input values
    movq    %rdi, %r12           # r12 = m
    movq    %rsi, %r13           # r13 = n
    movq    %rdx, %rbp           # rbp = A
    movq    %rcx, %r14           # r14 = s
    movq    %r8,  %r15           # r15 = q
    movq    %r9,  %rbx           # rbx = p
    
    # Zero out s[0..m-1]
    xorpd   %xmm0, %xmm0
    testq   %r12, %r12
    jle     .L_zero_done
    # Zero m doubles
    xorq    %rax, %rax           # rax = 0 (index)
    .L_zero_loop:
    cmpq    %r12, %rax
    jge     .L_zero_done
    movsd   %xmm0, 0(%r14, %rax, 8)
    incq    %rax
    jmp     .L_zero_loop
    .L_zero_done:
    
    # Main computation
    # For i = 0 to n-1:
    #   ri = r[i]
    #   row = A + i*m
    #   qacc = 0
    #   For j = 0 to m-1:
    #     val = row[j]
    #     s[j] += val * ri
    #     qacc += val * p[j]
    #   q[i] = qacc
    
    testq   %r13, %r13
    jle     .L_all_done
    
    xorq    %r14, %r14           # No, r14 = s. Let me use different regs.
    
    # Let me reassign:
    # r12 = m
    # r13 = n  
    # rbp = A
    # r14 = s
    # r15 = q
    # rbx = p
    # r11 = r
    
    # Loop variable for i: use rax
    # Loop variable for j: use rcx
    
    xorq    %rax, %rax           # i = 0
    
    .L_row_loop:
    cmpq    %r13, %rax
    jge     .L_all_done
    
    # ri = r[i]
    movsd   0(%r11, %rax, 8), %xmm0
    
    # row pointer = A + i*m
    movq    %rax, %rcx
    imulq   %r12, %rcx
    leaq    0(%rbp, %rcx), %rcx   # rcx = &A[i*m]
    
    # qacc = 0
    xorpd   %xmm3, %xmm3
    
    # Inner loop
    xorq    %rdi, %rdi           # j = 0
    testq   %r12, %r12
    je      .L_row_inner_done
    
    .L_col_loop:
    cmpq    %r12, %rdi
    jge     .L_row_inner_done
    
    # val = A[i*m + j]
    movsd   0(%rcx, %rdi, 8), %xmm1
    
    # s[j] += val * ri
    mulsd   %xmm0, %xmm1              # xmm1 = val * ri
    addsd   0(%r14, %rdi, 8), %xmm1   # xmm1 = s[j] + val*ri
    movsd   %xmm1, 0(%r14, %rdi, 8)
    
    # qacc += val * p[j]
    # Reload val since xmm1 was modified
    movsd   0(%rcx, %rdi, 8), %xmm1   # xmm1 = val
    mulsd   0(%rbx, %rdi, 8), %xmm1   # xmm1 = val * p[j]
    addsd   %xmm1, %xmm3              # qacc += val * p[j]
    
    incq    %rdi
    jmp     .L_col_loop
    
    .L_row_inner_done:
    # q[i] = qacc
    movsd   %xmm3, 0(%r15, %rax, 8)
    
    incq    %rax
    jmp     .L_row_loop
    
    .L_all_done:
    popq    %rbp
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret
    
    .size bicg, .-bicg
