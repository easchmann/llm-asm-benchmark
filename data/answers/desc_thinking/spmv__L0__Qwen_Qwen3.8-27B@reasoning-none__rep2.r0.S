	.text
	.globl spmv
	.type spmv, @function
spmv:
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$64, %rsp

	# Save callee-saved registers we intend to use
	# r12 = nrows
	# r13 = rowptr
	# r14 = col
	# r15 = val
	# rbx = x
	# rax = y (from stack)

	movq	%rdi, %r12		# r12 = nrows
	movq	%rdx, %r13		# r13 = rowptr
	movq	%rcx, %r14		# r14 = col
	movq	%r8,  %r15		# r15 = val
	movq	%r9,  %rbx		# rbx = x
	movq	(%rbp+8), %rax	# rax = y

	# Outer loop: i from 0 to nrows-1
	xorl	%ecx, %ecx		# ecx = i

.L_outer_start:
	cmpl	%ecx, %r12d
	jge	.L_outer_end

	# rowptr[i] and rowptr[i+1]
	movq	(%r13,%rcx,8), %rdi		# rdi = rowptr[i]
	movq	8(%r13,%rcx,8), %rsi		# rsi = rowptr[i+1]

	# Accumulator
	xorpd	%xmm0, %xmm0		# xmm0 = 0.0

	# Inner loop: k from rdi to rsi-1
	movq	%rdi, %rdx		# rdx = k

.L_inner_start:
	cmpq	%rdx, %rsi
	jge	.L_inner_end

	# col_k = col[k]
	movq	(%r14,%rdx,8), %rcx		# rcx = col[k]  (clobbers ecx, but we use rdx as k)
	
	# x[col_k]
	movsd	(%rbx,%rcx,8), %xmm1		# xmm1 = x[col[k]]
	
	# val[k]
	movsd	(%r15,%rdx,8), %xmm2		# xmm2 = val[k]
	
	# multiply and add
	mulsd	%xmm1, %xmm2		# xmm2 *= xmm1
	addsd	%xmm2, %xmm0		# xmm0 += xmm2

	incq	%rdx
	jmp	.L_inner_start

.L_inner_end:
	# y[i] = xmm0
	movsd	%xmm0, (%rax,%rcx,8)	# y[i] = sum

	incl	%ecx
	jmp	.L_outer_start

.L_outer_end:
	leaveq
	retq

	.size spmv, .-spmv
	.section .note.GNU-stack, "", @progbits
