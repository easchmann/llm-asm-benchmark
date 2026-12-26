	.text
	.globl spmv
	.type spmv, @function
spmv:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11

	# Arguments (System V calling convention for x86-64):
	# rdi = nrows
	# rsi = ncols
	# rdx = rowptr
	# rcx = col
	# r8  = val
	# r9  = x
	# [rbp+8] after pushes? Actually, 7th arg is on stack at original [rsp+0] before push rbp
	# Let's be careful with stack layout.
	
	# After pushq %rbp and movq %rsp, %rbp, rsp points to the saved rbp.
	# Then we push callee-saved regs: rbx, r12, r13, r14, r15, r11 (6 pushes)
	# The 7th argument (y) is at the original stack location, which is now at rbp + 8 + 6*8 = rbp + 56
	# Wait: 
	# Initial: 
	#   rsp+0: y (7th arg)
	#   rsp+8: (return address)
	# After pushq %rbp:
	#   rsp+0: rbp_old
	#   rsp+8: y
	#   rsp+16: return address
	# movq %rsp, %rbp: rbp = rsp, so rbp+0 = rbp_old, rbp+8 = y, rbp+16 = return addr
	# Then we push: rbx, r12, r13, r14, r15, r11
	# So after 6 more pushes, rsp = rbp - 48
	# y is at rbp + 8

	movq	%rdi, %r12		# r12 = nrows
	# rsi = ncols (not needed for loop bounds, only for validation)
	movq	%rdx, %r13		# r13 = rowptr
	movq	%rcx, %r14		# r14 = col
	movq	%r8,  %r15		# r15 = val
	movq	%r9,  %rbx		# rbx = x
	movq	%rbp, %rax		# We'll use rbp for stack frame, so use another reg for y
	# Actually, let's load y into a register
	movq	8(%rbp), %r11		# r11 = y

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
	popq	%rbp
	retq

	.size spmv, .-spmv
	.section .note.GNU-stack, "", @progbits
