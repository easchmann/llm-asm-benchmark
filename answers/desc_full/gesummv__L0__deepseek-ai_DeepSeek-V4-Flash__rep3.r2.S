	.text
	.globl	gesummv
	.type	gesummv, @function

gesummv:
	# Save callee-saved registers
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Arguments:
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rdx = A
	# rcx = B
	# r8  = tmp
	# r9  = x
	# 8(%rbp) actually? No—use stack for y? We'll put in r10 after prologue.
	
	# We need to preserve r10 (y) across calls? It is not callee-saved in SysV,
	# but we can store it in a callee-saved reg. We'll place y into r15 later.

	movq	%rdi, %r11		# n
	movq	%rdx, %r12		# A
	movq	%rcx, %r13		# B
	movq	%r8,  %r14		# tmp
	movq	%r9,  %rbx		# x
	# y is at 8(%rsp) if we pushed 6 regs? Tentatively:
	# But better: at function entry, rsp points to return address. After 6 pushes, rsp is 48 bytes lower.
	# The original y was passed in %r10. We can copy it into a callee-saved reg now.
	movq	%r10, %r15		# y

	# Broadcast scalars
	vbroadcastsd	%xmm0, %ymm10
	vbroadcastsd	%xmm1, %ymm11

	# i = 0
	xorq	%rbp, %rbp		# i

.Louter:
	cmpq	%r11, %rbp
	jge	.Ldone

	# zero tmp[i] and y[i]
	leaq	(%r14,%rbp,8), %rax	# &tmp[i]
	vmovsd	%xmm12, (%rax)		# zero (or use vxorpd)
	leaq	(%r15,%rbp,8), %rax	# &y[i]
	vmovsd	%xmm12, (%rax)		# zero

	# zero accumulators
	vxorpd	%ymm12, %ymm12, %ymm12
	vxorpd	%ymm13, %ymm13, %ymm13

	# j = 0
	xorq	%rcx, %rcx

.Linner:
	cmpq	%r11, %rcx
	jge	.Linner_done

	# index = i*n + j
	movq	%rbp, %rax
	imulq	%r11, %rax
	addq	%rcx, %rax

	# load A[index], B[index]
	shlq	$3, %rax		# *8
	movq	%r12, %rdx
	addq	%rax, %rdx
	vmovsd	(%rdx), %xmm0		# A[i,j]

	movq	%r13, %rdx
	addq	%rax, %rdx
	vmovsd	(%rdx), %xmm1		# B[i,j]

	# load x[j]
	leaq	(%rbx,%rcx,8), %rdx
	vmovsd	(%rdx), %xmm2

	# tmp_acc += A * x
	vmulsd	%xmm2, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm12, %xmm12

	# y_acc += B * x
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm13, %xmm13

	incq	%rcx
	jmp	.Linner

.Linner_done:
	# y[i] = alpha*tmp_acc + beta*y_acc
	vmulsd	%xmm10, %xmm12, %xmm0
	vmulsd	%xmm11, %xmm13, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# store to y[i]
	leaq	(%r15,%rbp,8), %rdx
	vmovsd	%xmm0, (%rdx)

	incq	%rbp
	jmp	.Louter

.Ldone:
	# Epilogue
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gesummv, .-gesummv
