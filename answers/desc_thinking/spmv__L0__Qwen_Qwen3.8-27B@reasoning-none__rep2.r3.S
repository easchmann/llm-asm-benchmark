	.text
	.globl spmv
	.type spmv, @function
spmv:
	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11

	# Arguments (System V calling convention for x86-64):
	# rdi = nrows
	# rsi = ncols (not used)
	# rdx = rowptr
	# rcx = col
	# r8  = val
	# r9  = x
	# [rsp+0] = y (7th arg, on stack)

	movq	%rdi, %r12		# r12 = nrows
	movq	%rdx, %r13		# r13 = rowptr
	movq	%rcx, %r14		# r14 = col
	movq	%r8,  %r15		# r15 = val
	movq	%r9,  %rbx		# rbx = x
	movq	(%rsp), %r11	# r11 = y

	# Outer loop: i from 0 to nrows-1
	xorl	%ecx, %ecx		# ecx = i

.L_outer_start:
	movq	%rcx, %r8		# r8 = i (as 64-bit)
	cmpq	%r12, %r8		# compare i with nrows
	jge	.L_outer_end

	# rowptr[i] and rowptr[i+1]
	# rowptr is long*, so 8 bytes per element
	movq	(%r13,%r8,8), %rdi		# rdi = rowptr[i]
	movq	8(%r13,%r8,8), %rsi		# rsi = rowptr[i+1]

	# Accumulator
	xorpd	%xmm0, %xmm0		# xmm0 = 0.0

	# Inner loop: k from rdi to rsi-1
	movq	%rdi, %rdx		# rdx = k

.L_inner_start:
	cmpq	%rdx, %rsi
	jge	.L_inner_end

	# col_k = col[k]
	movq	(%r14,%rdx,8), %rax		# rax = col[k]

	# x[col_k]
	movsd	(%rbx,%rax,8), %xmm1		# xmm1 = x[col[k]]

	# val[k]
	movsd	(%r15,%rdx,8), %xmm2		# xmm2 = val[k]

	# multiply and add
	mulsd	%xmm1, %xmm2		# xmm2 *= xmm1
	addsd	%xmm2, %xmm0		# xmm0 += xmm2

	incq	%rdx
	jmp	.L_inner_start

.L_inner_end:
	# y[i] = xmm0
	movsd	%xmm0, (%r11,%r8,8)		# y[i] = sum

	incl	%ecx
	jmp	.L_outer_start

.L_outer_end:
	# Restore callee-saved registers
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	retq

	.size spmv, .-spmv
	.section .note.GNU-stack, "", @progbits
