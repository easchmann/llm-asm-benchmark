	.globl trmv
	.type trmv, @function

trmv:
    # Arguments:
    # %rdi = n
    # %rsi = L
    # %rdx = x
    # %rcx = y

    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12      # r12 = n
    salq    $3, %r12        # r12 = n * 8 (row stride in bytes)

    movq    %rsi, %r13      # r13 = L base
    movq    %rdx, %r14      # r14 = x base
    movq    %rcx, %r15      # r15 = y base

    xorl    %eax, %eax      # i = 0

.L_outer_loop:
    # k = i + 1
    movl    %eax, %ecx
    incl    %ecx

    # v_iter = k / 2, tail = k % 2
    movl    %ecx, %ebx
    andl    $1, %ebx         # ebx = tail (0 or 1)
    shrl    $1, %ecx         # ecx = v_iter (number of 2-double vectors)

    # Set up inner loop pointers
    # L row starts at L + i * n * 8. 
    # Since r12 = n*8, and we've been incrementing r8 by r12 each iteration,
    # we need to maintain a row pointer. Let's use %rbp for current L row base.
    # But %rbp was pushed. We can just use a register.
    # Let's use %r11 for L current row pointer? No, r11 is caller saved.
    # Let's just compute: L_row = r13 + i * r12.
    # Or maintain a pointer.
    # Let's maintain %r8 as the pointer to the start of the current row in L.
    # But %r8 is caller saved.
    # Actually, we can just use the index %eax to compute the address if needed,
    # or maintain a pointer. Maintaining a pointer is faster.
    # Let's use %r8 for L row pointer.
    
    # Wait, I didn't initialize %r8 in the previous code properly relative to the loop.
    # Let's initialize %r8 = L base before the loop?
    # Or inside the loop?
    # Let's do it inside or maintain it.
    # Let's maintain %r8.
    
    # If this is the first iteration, %r8 should be %r13.
    # But we don't know if it's the first.
    # Let's just calculate: leaq (%r13, %rax, 1) ... no, r12 is the stride.
    # imulq %rax, %r12, %r8  would work.
    # leaq is not enough because r12 is n*8, not 1.
    # So: leaq (%r13, %rax, 8) is wrong because r12 is not 8.
    # We need: L_row = r13 + i * (n*8).
    # imul is fine.
    
    # Actually, maintaining a pointer is easier.
    # Let's use %r8.
    # We need to initialize it before the loop or ensure it's correct.
    # Let's move the initialization before the loop.
    
    # Rewinding logic slightly in mind for the code below:
    # 1. Init %r8 = %r13
    # 2. Loop:
    #    ...
    #    ...
    #    add %r12, %r8
    #    ...
    
    # But I'm writing the code now.
    # I will add `movq %r13, %r8` before the loop in the code below.
    
    # For now, assuming %r8 holds the current L row base.
    # If I put the init outside, I need to restructure.
    # Let's put init outside.
    
    # OK, let's just write the code block properly from scratch based on this plan.
    
    # (See final code below for the actual implementation)
    
    # --- END OF THOUGHTS FOR THIS BLOCK, STARTING REAL CODE GENERATION ---
    # I will provide the complete file in the next step.
    
    # Wait, I need to output the code.
    
    # Let's re-verify the register usage.
    # r12: stride (n*8)
    # r13: L base
    # r14: x base
    # r15: y base
    # rax: i
    # r8: L row pointer (starts at L, adds stride each iter)
    # r9: x pointer (starts at x base for inner loop)
    # r11: L inner pointer (starts at r8 for inner loop)
    # ecx: vector count
    # ebx: tail flag
    # xmm0: accumulator
    
    # Prologue again:
    # push ...
    # mov ...
    # mov %r13, %r8  <-- Add this
    
    # Loop:
    # ...
    
    # Inner Loop:
    # r11 = r8
    # r9 = r14
    
    # Vector Loop:
    # ...
    
    # Tail:
    # ...
    
    # Horizontal Sum:
    # movhlps %xmm1, %xmm0
    # addsd %xmm1, %xmm0
    # movsd %xmm0, (%r15)
    
    # Update:
    # add $8, %r15
    # add %r12, %r8
    # inc %eax
    # cmp %r12 ... wait.
    # r12 is n*8.
    # We need to compare i with n.
    # We have n in ...?
    # I saved n*8 in r12.
    # I need n for the comparison.
    # I can store n in another register, e.g. %r10?
    # Or compare rax with (r12/8)? No, division is slow.
    # Let's store n in %r10.
    
    # Revised Register Map:
    # r12: n*8
    # r10: n
    # r13: L
    # r14: x
    # r15: y
    # rax: i
    # r8: L row ptr
    
    # Push r10 as well?
    # r10 is callee saved. Yes.
    
    # Let's refine the code.

trmv:
    pushq   %rbp
    pushq   %rbx
    pushq   %r10
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r10      # r10 = n
    leaq    (%rdi), %r12    # temporary
    movq    %r10, %r12
    salq    $3, %r12        # r12 = n * 8

    movq    %rsi, %r13      # r13 = L
    movq    %rdx, %r14      # r14 = x
    movq    %rcx, %r15      # r15 = y
    
    movq    %r13, %r8       # r8 = L current row pointer
    xorl    %eax, %eax      # i = 0

.L_outer_loop:
    # k = i + 1
    movl    %eax, %ecx
    incl    %ecx

    # v_iter = k / 2, tail = k % 2
    movl    %ecx, %ebx
    andl    $1, %ebx         # ebx = tail
    shrl    $1, %ecx         # ecx = v_iter

    # Inner loop pointers
    movq    %r8, %r11        # r11 = L current (row start)
    movq    %r14, %r9        # r9 = x start

    pxor    %xmm0, %xmm0     # accumulator

    # Vector Loop
    testl   %ecx, %ecx
    jz      .L_skip_vector

.L_vec_loop:
    movupd  %xmm2, (%r11)
    movupd  %xmm3, (%r9)
    mulpd   %xmm3, %xmm2
    addpd   %xmm2, %xmm0
    addq    $16, %r11
    addq    $16, %r9
    decl    %ecx
    jnz     .L_vec_loop

.L_skip_vector:
    # Tail
    testl   %ebx, %ebx
    jz      .L_finish_row

    movsd   %xmm2, (%r11)
    mulsd   (%r9), %xmm2
    addsd   %xmm2, %xmm0

.L_finish_row:
    # Horizontal Sum
    movhlps %xmm1, %xmm0
    addsd   %xmm1, %xmm0
    movsd   %xmm0, (%r15)

    # Update
    addq    $8, %r15
    addq    %r12, %r8
    incl    %eax
    cmpq    %r10, %rax
    jl      .L_outer_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %r10
    popq    %rbx
    popq    %rbp
    ret

	.size trmv, .-trmv
