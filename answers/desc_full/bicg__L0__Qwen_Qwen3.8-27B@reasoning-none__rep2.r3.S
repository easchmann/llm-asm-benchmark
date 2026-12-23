	.text
	.globl bicg
	.type bicg, @function
	.size bicg, .-bicg

bicg:
	# Arguments (System V AMD64 ABI):
	# %rdi = m
	# %rsi = n
	# %rdx = A
	# %rcx = s
	# %r8  = q
	# %r9  = p
	# [rsp+8] = r

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r11

	# After 6 pushes, r is at [rsp + 6*8 + 8] = [rsp + 56]
	movq	56(%rsp), %r15    # r15 = r pointer

	# Save m and n to callee-saved registers
	movq	%rdi, %rbx        # rbx = m
	movq	%rsi, %r12        # r12 = n

	# Zero s[0..m-1]
	# Use xorpd to get zero in xmm register
	xorpd	%xmm0, %xmm0
	movq	$0, %r14
.Lzero_s:
	cmpq	%rbx, %r14
	jge	.Lzero_s_done
	movsd	%xmm0, (%rcx,%r14,8)
	addq	$1, %r14
	jmp	.Lzero_s
.Lzero_s_done:

	# Outer loop: i = 0 to n-1
	movq	$0, %r13
.Louter:
	cmpq	%r12, %r13
	jge	.Ldone

	# q[i] = 0.0
	movsd	%xmm0, (%r8,%r13,8)

	# Load r_i = r[i]
	movsd	(%r15,%r13,8), %xmm1

	# Compute row base: A + i*m
	movq	%r13, %r14
	imulq	%rbx, %r14
	leaq	(%rdx,%r14,8), %r11   # r11 = A + i*m

	# Inner loop: j = 0 to m-1
	movq	$0, %r14
.Linner:
	cmpq	%rbx, %r14
	jge	.Linner_done

	# a = A[i*m + j]
	movsd	(%r11,%r14,8), %xmm5

	# Copy a to xmm2 for the second use
	movapd	%xmm5, %xmm2

	# s[j] += r_i * a
	mulsd	%xmm1, %xmm5            # xmm5 = r_i * a
	addsd	(%rcx,%r14,8), %xmm5   # xmm5 = s[j] + r_i*a
	movsd	%xmm5, (%rcx,%r14,8)   # s[j] = xmm5

	# q[i] += a * p[j]
	movsd	(%r9,%r14,8), %xmm6    # xmm6 = p[j]
	mulsd	%xmm6, %xmm2            # xmm2 = a * p[j]
	addsd	(%r8,%r13,8), %xmm2    # xmm2 = q[i] + a*p[j]
	movsd	%xmm2, (%r8,%r13,8)    # q[i] = xmm2

	addq	$1, %r14
	jmp	.Linner
.Linner_done:

	addq	$1, %r13
	jmp	.Louter
.Ldone:

	# Restore callee-saved registers
	popq	%r11
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx

	ret
	.section .rodata
	.align 8
.LC0:
	.zero 8
	.previous
	.text
	.section .note.GNU-stack,"",@progbits
	.size bicg, .-bicg
