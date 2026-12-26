	.text
	.globl spmv
	.type spmv, @function

spmv:
	# Arguments (System V, x86-64):
	# rdi: nrows
	# rsi: ncols
	# rdx: rowptr
	# rcx: col
	# r8:  val
	# r9:  x
	# 8(%rsp): y

	# Load y from the stack
	movq	8(%rsp), %r10		# r10 = y

	# Save pointers to callee-saved or other registers
	# We'll use r11 for rowptr, r12 for col, r13 for val, r14 for x
	movq	%rdx, %r11		# r11 = rowptr
	movq	%rcx, %r12		# r12 = col
	movq	%r8,  %r13		# r13 = val
	movq	%r9,  %r14		# r14 = x

	# rdi = nrows (row count)
	# We'll use rax as the row index i

	xorl	%eax, %eax		# i = 0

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
	movq	(%r12,%rbx,8), %r8		# r8 = col[k]

	# val_k = val[k]
	movsd	(%r13,%rbx,8), %xmm1		# xmm1 = val[k]

	# x_col = x[col_k]
	movsd	(%r14,%r8,8), %xmm2		# xmm2 = x[col[k]]

	# sum += val_k * x_col
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

	incq	%rbx
	jmp	.Linner_loop

.Linner_done:
	# y[i] = sum
	movsd	%xmm0, (%r10,%rax,8)

	incq	%rax
	jmp	.Lrow_loop

.Ldone:
	ret

	.size spmv, .-spmv
