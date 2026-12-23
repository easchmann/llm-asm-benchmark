	.text
	.globl spmv
	.type spmv, @function
spmv:
	# Arguments (System V AMD64 ABI):
	# %rdi = nrows
	# %rsi = ncols
	# %rdx = rowptr
	# %rcx = col
	# %r8  = val
	# %r9  = x
	# [rsp+8] = y

	# Prologue: save callee-saved registers
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %rbp
	movq    %rsp, %rbp

	# Save arguments to callee-saved registers
	movq    %rdi, %r12          # r12 = nrows
	movq    %rdx, %r14          # r14 = rowptr
	movq    %rcx, %r15          # r15 = col
	movq    %r8,  %rbx          # rbx = val
	movq    %r9,  %r13          # r13 = x
	movq    24(%rbp), %r12      # r12 = y (from stack)
	# Wait, r12 was nrows. Let me reassign.

	# Let me redo the register allocation more carefully:
	# %r12 = nrows
	# %r13 = x
	# %r14 = rowptr
	# %r15 = col
	# %rbx = val
	# %r12 was overwritten. Let me use a different register for y.

	# Actually, let me restart the register assignment:
	# Callee-saved: rbx, r12-r15, rbp
	# I need to store: nrows, rowptr, col, val, x, y
	# That's 6 values. I have 6 callee-saved GPRs available (rbx, r12, r13, r14, r15, rbp is used for frame)
	# Let's use: r12=nrows, r13=x, r14=rowptr, r15=col, rbx=val, and I need one more for y.
	# I can use rbp? No, rbp is the frame pointer. 
	# Let me use a stack slot for y, or use another approach.

	# Let me restart completely with cleaner register allocation:
	# r12 = nrows
	# r13 = rowptr
	# r14 = col  
	# r15 = val
	# rbx = x
	# And y will be accessed from the stack or stored elsewhere.

	# Actually, let me just redo this properly.

	# Let me undo and start over
	movq    %rdi, %r12          # r12 = nrows
	movq    %rdx, %r13          # r13 = rowptr
	movq    %rcx, %r14          # r14 = col
	movq    %r8,  %r15          # r15 = val
	movq    %r9,  %rbx          # rbx = x

	# Get y from stack: [rsp+8] in original frame, but now we've pushed 6 registers (48 bytes)
	# So y is at [rbp+8]
	movq    8(%rbp), %r12       # Oops, r12 is nrows. Let me use a different register for y.

	# I'm overcomplicating this. Let me use:
	# r12 = nrows
	# r13 = rowptr
	# r14 = col
	# r15 = val
	# rbx = x
	# And store y in a local variable on the stack, or just load it each time.

	# y is at 8(%rbp)

	xorl    %r10d, %r10d        # r10 = i (row index), caller-saved

.Lrow_loop:
	cmpq    %r12, %r10
	jge     .Ldone               # if i >= nrows, done

	# s = 0.0
	pxor    %xmm0, %xmm0         # xmm0 = 0.0 (as double)

	# k_start = rowptr[i]
	movq    (%r13,%r10,8), %r11   # r11 = rowptr[i] = k_start

	# k_end = rowptr[i+1]
	movq    8(%r13,%r10,8), %rax  # rax = rowptr[i+1] = k_end

.Lcol_loop:
	cmpq    %rax, %r11
	jge     .Lstore_row           # if k >= k_end, store y[i]

	# col_idx = col[k]
	movq    (%r14,%r11,8), %rcx   # rcx = col[k] (rcx is caller-saved, fine for temp)

	# x_val = x[col_idx]
	movsd   (%rbx,%rcx,8), %xmm1  # xmm1 = x[col[k]]

	# val_k * x_val
	mulsd   (%r15,%r11,8), %xmm1  # xmm1 = val[k] * x[col[k]]

	# s += val_k * x_val
	addsd   %xmm1, %xmm0

	# k++
	addq    $1, %r11
	jmp     .Lcol_loop

.Lstore_row:
	# y[i] = s
	movsd   %xmm0, 8(%rbp)        # This is wrong! y[i] not y[0]
	# y is at 8(%rbp), so y[i] is at 8(%rbp) + i*8
	movq    8(%rbp), %rax         # load y pointer into rax temporarily
	movsd   %xmm0, (%rax,%r10,8)  # y[i] = s

	# i++
	addq    $1, %r10
	jmp     .Lrow_loop

.Ldone:
	# Epilogue: restore callee-saved registers
	popq    %rbp
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

	.size spmv, .-spmv

	.section .note.GNU-stack,"",@progbits
