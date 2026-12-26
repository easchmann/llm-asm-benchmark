	.text
	.globl	gesummv
	.type	gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B, double *tmp,
#              const double *x, double *y)
#
# rdi = n, xmm0 = alpha, xmm1 = beta
# rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y

gesummv:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi
	jle	.Ldone

	movq	%rdi, %r10		# r10 = n
	movq	%rdi, %r12
	shlq	$3, %r12		# r12 = n*8 = row byte stride

	vmovapd	%xmm0, %xmm12		# alpha
	vmovapd	%xmm1, %xmm13		# beta

	movq	%rsi, %r13		# A row ptr
	movq	%rdx, %r14		# B row ptr
	movq	%rcx, %r15		# tmp
	xorq	%rbp, %rbp		# i = 0

.Lrow_loop:
	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3
	vxorpd	%xmm10, %xmm10, %xmm10	# scalar accA
	vxorpd	%xmm11, %xmm11, %xmm11	# scalar accB

	xorq	%rbx, %rbx		# j = 0

	# ---- unroll by 8 doubles ----
	movq	%r10, %rax
	andq	$-8, %rax		# rax = n & ~7
	testq	%rax, %rax
	jle	.L4_setup
.L8:
	vmovupd	(%r8,%rbx,8), %ymm8
	vmovupd	32(%r8,%rbx,8), %ymm9
	vmovupd	(%r13,%rbx,8), %ymm4
	vmovupd	32(%r13,%rbx,8), %ymm5
	vmovupd	(%r14,%rbx,8), %ymm6
	vmovupd	32(%r14,%rbx,8), %ymm7

	vmulpd	%ymm8, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmulpd	%ymm9, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmulpd	%ymm8, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	vmulpd	%ymm9, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$8, %rbx
	cmpq	%rax, %rbx
	jb	.L8

.L4_setup:
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1

	# ---- unroll by 4 doubles ----
	movq	%r10, %rax
	andq	$-4, %rax
	cmpq	%rax, %rbx
	jae	.Lreduce
.L4:
	vmovupd	(%r8,%rbx,8), %ymm8
	vmovupd	(%r13,%rbx,8), %ymm4
	vmovupd	(%r14,%rbx,8), %ymm6
	vmulpd	%ymm8, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmulpd	%ymm8, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1

	addq	$4, %rbx
	cmpq	%rax, %rbx
	jb	.L4

.Lreduce:
	# horizontal sums
	vextractf128	$1, %ymm0, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm4
	vunpckhpd	%xmm4, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm10

	vextractf128	$1, %ymm1, %xmm6
	vaddpd	%xmm6, %xmm1, %xmm6
	vunpckhpd	%xmm6, %xmm6, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm11

	# ---- scalar tail ----
.Ltail:
	cmpq	%r10, %rbx
	jae	.Lrow_end

	vmovsd	(%r8,%rbx,8), %xmm8
	vmovsd	(%r13,%rbx,8), %xmm4
	vmulsd	%xmm8, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm10, %xmm10
	vmovsd	(%r14,%rbx,8), %xmm6
	vmulsd	%xmm8, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm11, %xmm11

	incq	%rbx
	jmp	.Ltail

.Lrow_end:
	vmovsd	%xmm10, (%r15,%rbp,8)		# tmp[i]
	vmulsd	%xmm12, %xmm10, %xmm4		# alpha*tmp[i]
	vmulsd	%xmm13, %xmm11, %xmm5		# beta*ysum
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%rbp,8)		# y[i]

	addq	%r12, %r13			# next A row
	addq	%r12, %r14			# next B row
	incq	%rbp
	cmpq	%r10, %rbp
	jb	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
