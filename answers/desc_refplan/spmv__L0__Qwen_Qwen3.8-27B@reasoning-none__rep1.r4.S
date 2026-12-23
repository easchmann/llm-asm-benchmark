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

	# Save caller's values of callee-saved registers we'll use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Load y from the stack (after our pushes, the 7th arg is now at 40(%rsp))
	# Original 8(%rsp) is now at 8 + 5*8 = 48? Let's trace:
	# Entry: rbp? no, we haven't set frame pointer.
	# Stack at entry: [0]=ret? No, caller pushed ret addr before calling.
	# Actually, in leaf-like functions, 8(%rsp) at entry holds the 7th arg.
	# After pushing 5 values, the old 8(%rsp) is now at 8 + 40 = 48(%rsp)?
	# Wait: push decreases rsp by 8 each time.
	# Before pushes, 8(%rsp) = y.
	# After 1 push: old 8(%rsp) is at 16(%rsp)
	# After 2 pushes: old 8(%rsp) is at 24(%rsp)
	# After 3 pushes: old 8(%rsp) is at 32(%rsp)
	# After 4 pushes: old 8(%rsp) is at 40(%rsp)
	# After 5 pushes: old 8(%rsp) is at 48(%rsp)
	# But wait, the return address is at 0(%rsp) at entry. The 7th arg is at 8(%rsp) at entry.
	# After 5 pushes, the 7th arg is at 8 + 5*8 = 48(%rsp).
	movq	48(%rsp), %r10	# r10 = y

	# Set up pointer registers (using callee-saved regs we already saved)
	movq	%rdx, %r11		# r11 = rowptr
	movq	%rcx, %r12		# r12 = col
	movq	%r8,  %r13		# r13 = val
	movq	%r9,  %r14		# r14 = x

	# rdi = nrows
	xorl	%eax, %eax		# i = 0 (rax)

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
	# Restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx

	ret

	.size spmv, .-spmv
