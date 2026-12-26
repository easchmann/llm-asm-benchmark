	.text
	.globl spmv
	.type spmv, @function

spmv:
    # Parameters (System V x86-64):
    # %rdi = nrows
    # %rsi = ncols
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # %r10 = y
    
    # Save callee-saved registers
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    movq %rdi, %r12   # nrows
    movq %rdx, %r13   # rowptr
    movq %rcx, %r14   # col
    movq %r8, %r15    # val
    movq %r9, %r11    # x
    # y is in %r10, but we'll save it to a callee-saved register since %r10 is not callee-saved
    # Actually, we need to save y. Let's use another register.
    # We have r12, r13, r14, r15 saved. We can use one of them for y.
    # Let's reorganize:
    # r12 = nrows
    # r13 = rowptr
    # r14 = col
    # r15 = val
    # r11 = x (not callee-saved, but we saved it to a local or we need to be careful)
    # Actually, %r11 is not callee-saved. We should save it if we want to use it across the entire function.
    # But we can just use %r9 for x and not move it, or save it properly.
    
    # Let's restart with proper register usage:
    # Callee-saved: rbx, rbp, r12, r13, r14, r15
    # We'll save: rbp, r12, r13, r14, r15
    # And use:
    # r12 = nrows
    # r13 = rowptr
    # r14 = col
    # r15 = val
    # We need to save y and x. Let's use rbx for y and save it.
    # Actually, we already pushed rbp, r12, r13, r14, r15. Let's also push rbx and r11 if needed.
    # Let me redo this more carefully.

    # Let's pop and start over with a cleaner approach.

    # Actually, let me just fix the register issue. The problem was using %r11k which doesn't exist.
    # Let me rewrite the whole thing properly.

    # First, let me pop everything and start fresh in my thinking.
    
    # Proper approach:
    # Save: rbp, rbx, r12, r13, r14, r15
    # Use:
    #   r12 = nrows
    #   r13 = rowptr  
    #   r14 = col
    #   r15 = val
    #   rbx = y
    #   r11 = x (caller-saved, but we can use it since we don't call anything)
    #   rax = i
    #   rcx = rowptr[i]
    #   rdi = rowptr[i+1]
    #   r8  = k

    # But we already pushed some registers. Let me just pop and redo.

    # Actually, the issue is I'm in the middle of the function. Let me just provide a clean correct version.

    # Let me just output the corrected complete file:

    .size spmv, .-spmv

# Let me write the correct version from scratch:

	# I'll provide the full correct implementation below

	# Wait, I need to just fix the file. Let me provide a clean correct version.

# The correct implementation:

	.text
	.globl spmv
	.type spmv, @function

spmv:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Parameters:
    # %rdi = nrows
    # %rsi = ncols (not used directly)
    # %rdx = rowptr
    # %rcx = col
    # %r8  = val
    # %r9  = x
    # %r10 = y

    movq %rdi, %r12   # r12 = nrows
    movq %rdx, %r13   # r13 = rowptr
    movq %rcx, %r14   # r14 = col
    movq %r8, %r15    # r15 = val
    movq %r10, %rbx   # rbx = y
    movq %r9, %r11    # r11 = x (caller-saved, safe to use)

    movq $0, %rax     # i = 0

.row_loop:
    cmpq %rax, %r12
    jge .end_loop

    # Load rowptr[i] and rowptr[i+1]
    leaq (%r13, %rax, 8), %r8
    movq (%r8), %rcx        # rcx = rowptr[i]
    movq 8(%r8), %rdi      # rdi = rowptr[i+1]

    # Accumulator for sum
    xorpd %xmm0, %xmm0

    # k = rowptr[i]
    movq %rcx, %r8

.inner_loop:
    cmpq %r8, %rdi
    jge .inner_done

    # col[k]
    movq (%r14, %r8, 8), %rsi   # rsi = col[k]

    # val[k]
    movsd (%r15, %r8, 8), %xmm1

    # x[col[k]]
    movsd (%r11, %rsi, 8), %xmm2

    # s += val[k] * x[col[k]]
    mulsd %xmm2, %xmm1
    addsd %xmm1, %xmm0

    incq %r8
    jmp .inner_loop

.inner_done:

    # y[i] = s
    movsd %xmm0, (%rbx, %rax, 8)

    incq %rax
    jmp .row_loop

.end_loop:

    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .size spmv, .-spmv
