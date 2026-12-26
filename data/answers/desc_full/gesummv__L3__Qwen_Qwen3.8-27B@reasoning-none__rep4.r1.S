	.text
	.globl	gesummv
	.type	gesummv, @function

gesummv:
	# void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
	# SysV: rdi=n, rsi=alpha, rdx=beta, rcx=A, r8=B, r9=tmp, [rsp]=x, [rsp+8]=y

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Load x and y from stack
	# After pushing rbp and 4 regs, the arguments are at:
	# rbp+8: return address
	# rbp+16: x (7th arg)
	# rbp+24: y (8th arg)
	movq	16(%rbp), %r12    # x
	movq	24(%rbp), %r13    # y

	# Load alpha and beta into XMM registers
	# rsi = alpha, rdx = beta (these are in registers, not memory)
	# Convert to XMM
	movq	%rsi, %rax
	movq	%rax, %xmm4
	movq	%rdx, %rax
	movq	%rax, %xmm5

	# r14 = n
	movq	%rdi, %r14

	# Check n
	cmpq	$0, %r14
	jle	.Ldone

	# First pass: tmp[i] = dot(A[i], x) for i in 0..n-1
	movq	$0, %r11          # i = 0
.Louter1:
	cmpq	%r14, %r11
	jge	.Louter1_done

	# Compute row pointer for A[i]
	movq	%r14, %rax
	imulq	%r11, %rax        # rax = i * n
	leaq	(%rcx,%rax,8), %rax  # rax = &A[i][0]

	# Dot product
	pxor	%xmm1, %xmm1     # accumulator
	movq	$0, %r15          # j = 0
.Ldot1:
	cmpq	%r14, %r15
	jge	.Ldot1_done
	movsd	(%rax,%r15,8), %xmm0
	mulsd	(%r12,%r15,8), %xmm0
	addsd	%xmm0, %xmm1
	incl	%r15
	jmp	.Ldot1
.Ldot1_done:

	# Store to tmp[i]
	leaq	(%r9,%r11,8), %rax
	movsd	%xmm1, (%rax)

	incl	%r11
	jmp	.Louter1
.Louter1_done:

	# Second pass: y[i] = alpha * tmp[i] + beta * dot(B[i], x)
	movq	$0, %r11          # i = 0
.Louter2:
	cmpq	%r14, %r11
	jge	.Louter2_done

	# Compute row pointer for B[i]
	movq	%r14, %rax
	imulq	%r11, %rax        # rax = i * n
	leaq	(%r8,%rax,8), %rax  # rax = &B[i][0]

	# Dot product
	pxor	%xmm1, %xmm1     # accumulator
	movq	$0, %r15          # j = 0
.Ldot2:
	cmpq	%r14, %r15
	jge	.Ldot2_done
	movsd	(%rax,%r15,8), %xmm0
	mulsd	(%r12,%r15,8), %xmm0
	addsd	%xmm0, %xmm1
	incl	%r15
	jmp	.Ldot2
.Ldot2_done:

	# y[i] = alpha * tmp[i] + beta * xmm1
	leaq	(%r9,%r11,8), %rax
	movsd	(%rax), %xmm2       # xmm2 = tmp[i]
	mulsd	%xmm4, %xmm2        # xmm2 = alpha * tmp[i]
	mulsd	%xmm5, %xmm1        # xmm1 = beta * dot(B[i], x)
	addsd	%xmm2, %xmm1        # xmm1 = result

	# Store to y[i]
	leaq	(%r13,%r11,8), %rax
	movsd	%xmm1, (%rax)

	incl	%r11
	jmp	.Louter2
.Louter2_done:

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret

	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
