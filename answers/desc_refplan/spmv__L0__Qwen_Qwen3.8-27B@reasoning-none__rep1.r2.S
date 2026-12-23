	.text
	.globl spmv
	.type spmv, @function
spmv:
	# Arguments:
	# rdi: nrows
	# rsi: ncols (unused)
	# rdx: rowptr
	# rcx: col
	# r8: val
	# r9: x
	# 8(%rsp): y

	# Save y before we push anything to preserve stack offset
	movq	8(%rsp), %r10		# r10 = y

	# Save rbx which we'll use for inner loop counter
	pushq	%rbx

	# Setup pointer registers (all caller-saved)
	# rdi = nrows (keep as is)
	# rsi = rowptr (was ncols, we don't need ncols)
	# rdx = col (was rowptr)
	# rcx = val (was col)
	# r8 = x (was val)
	# r10 = y (loaded above)
	# r9 = x (original, we'll use r8 for x pointer)
	
	movq	%rdx, %r11		# r11 = rowptr (was rdx)
	movq	%rcx, %r12		# r12 = col (was rcx)
	movq	%r8, %r13		# r13 = val (was r8)
	movq	%r9, %r14		# r14 = x (was r9)
	# r10 = y already
	# rdi = nrows

	# rax = i (row index)
	xorl	%eax, %eax

.Lrow_loop:
	cmpq	%rdi, %rax
	jge	.Ldone

	# k = rowptr[i]
	movq	(%r11,%rax,8), %rbx		# rbx = k = rowptr[i]
	
	# end = rowptr[i+1]
	movq	8(%r11,%rax,8), %r15		# r15 = end = rowptr[i+1]

	# sum = 0.0
	pxor	%xmm0, %xmm0

.Linner_loop:
	cmpq	%r15, %rbx
	jge	.Linner_done

	# col_k = col[k]
	movq	(%r12,%rbx,8), %r15		# r15 = col[k] (reuse r15, we're done with end)
	
	# Wait, I need end for the loop comparison. Let me use a different register.
	# Let me use r15 for col_k and keep end somewhere else.
	# Actually, let me redo this properly.
	
	# I'll use:
	# rbx = k
	# r15 = end (rowptr[i+1])
	# r12 = col pointer
	# r13 = val pointer
	# r14 = x pointer
	# r10 = y pointer
	# r11 = rowptr pointer
	# rdi = nrows
	# rax = i
	
	# I need a temp for col_k. Let me use r8 or r9.
	# r8 and r9 are free now.
	
	# Let me rewrite more carefully.
	
	movq	(%r11,%rax,8), %rbx		# rbx = k = rowptr[i]
	movq	8(%r11,%rax,8), %r15		# r15 = end = rowptr[i+1]
	
	pxor	%xmm0, %xmm0

.Linner_loop2:
	cmpq	%r15, %rbx
	jge	.Linner_done2

	# col_k = col[k]
	movq	(%r12,%rbx,8), %r8		# r8 = col[k]

	# val_k = val[k]
	movsd	(%r13,%rbx,8), %xmm1		# xmm1 = val[k]

	# x_col = x[col_k]
	movsd	(%r14,%r8,8), %xmm2		# xmm2 = x[col_k]

	# sum += val_k * x_col
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%rbx
	jmp	.Linner_loop2

.Linner_done2:
	# y[i] = sum
	movsd	%xmm0, (%r10,%rax,8)

	incq	%rax
	jmp	.Lrow_loop

.Ldone:
	popq	%rbx
	ret

	.size spmv, .-spmv
