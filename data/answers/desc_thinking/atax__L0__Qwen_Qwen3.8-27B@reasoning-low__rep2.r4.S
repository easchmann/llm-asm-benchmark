	.globl atax
	.type atax, @function
	.text
	.section .note.GNU-stack,"",%progbits

atax:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# m
	movq	%rsi, %r13		# n
	movq	%rdx, %r14		# A
	movq	%rcx, %r15		# x
	movq	%r8,  %rbx		# y
	movq	%r9,  %r11		# tmp

	# --- Zero y[0..n-1] ---
	movq	%rbx, %r10
	movq	%r13, %rcx
	shrq	$3, %rcx
	jz	.L_zero_t
.L_zero_l:
	vxorps	%ymm0, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10)
	addq	$64, %r10
	decq	%rcx
	jnz	.L_zero_l
.L_zero_t:
	movq	%r13, %rcx
	andq	$7, %rcx
	jz	.L_zero_d
.L_zero_tl:
	vxorps	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10)
	addq	$8, %r10
	decq	%rcx
	jnz	.L_zero_tl
.L_zero_d:

	# --- Outer loop: i = 0 to m-1 ---
	xorl	%eax, %eax

.L_outer:
	# r10 = A + i*n*8
	movq	%r13, %r10
	imulq	%rax, %r10
	shlq	$3, %r10
	leaq	(%r14, %r10), %r10

	# --- Compute dot = sum_j A[i*n+j] * x[j] ---
	vxorps	%ymm0, %ymm0, %ymm0
	vxorps	%ymm1, %ymm1, %ymm1
	vxorps	%ymm2, %ymm2, %ymm2
	vxorps	%ymm3, %ymm3, %ymm3

	movq	%r10, %r8
	movq	%r15, %r9

	movq	%r13, %rcx
	shrq	$2, %rcx
	jz	.L_dot_t
.L_dot_l:
	vmovupd	(%r8),		%ymm4
	vmovupd	(%r9),		%ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%r8),	%ymm4
	vmovupd	32(%r9),	%ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	64(%r8),	%ymm4
	vmovupd	64(%r9),	%ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%r8),	%ymm4
	vmovupd	96(%r9),	%ymm5
	vmulpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$128, %r8
	addq	$128, %r9
	decq	%rcx
	jnz	.L_dot_l
.L_dot_t:
	movq	%r13, %rcx
	andq	$3, %rcx
	jz	.L_dot_r
.L_dot_tl:
	vmovsd	(%r8), %xmm4
	vmovsd	(%r9), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %r8
	addq	$8, %r9
	decq	%rcx
	jnz	.L_dot_tl
.L_dot_r:
	# Reduce four ymm accumulators to one
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	# Horizontal sum: ymm0 -> single double in xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# Store tmp[i]
	vmovsd	%xmm0, (%r11, %rax, 8)

	# --- y[j] += A[i*n+j] * tmp[i] ---
	vbroadcastsd	%xmm0, %ymm4

	movq	%r10, %r8
	movq	%rbx, %r9

	movq	%r13, %rcx
	shrq	$2, %rcx
	jz	.L_yup_t
.L_yup_l:
	vmovupd	(%r8),		%ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vmovupd	(%r9),		%ymm6
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, (%r9)

	addq	$32, %r8
	addq	$32, %r9
	decq	%rcx
	jnz	.L_yup_l
.L_yup_t:
	movq	%r13, %rcx
	andq	$3, %rcx
	jz	.L_yup_d
.L_yup_tl:
	vmovsd	(%r8), %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vmovsd	(%r9), %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%r9)
	addq	$8, %r8
	addq	$8, %r9
	decq	%rcx
	jnz	.L_yup_tl
.L_yup_d:

	incq	%rax
	cmpq	%r12, %rax
	jb	.L_outer

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size atax, . - atax
