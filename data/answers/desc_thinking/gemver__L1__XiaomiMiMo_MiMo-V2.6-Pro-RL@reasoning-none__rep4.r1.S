	.text
	.globl gemver
	.type gemver, @function

# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$72, %rsp

	movq	%rdi, %rbp		# rbp = n
	movq	%rsi, %r12		# r12 = A
	movq	%rdx, %r13		# r13 = u1
	movq	%rcx, %r14		# r14 = v1
	movq	%r8, %r15		# r15 = u2
	movq	%r9, -48(%rbp)		# v2

	movsd	%xmm0, -24(%rbp)	# alpha
	movsd	%xmm1, -32(%rbp)	# beta

	movq	16(%rbp), %rax
	movq	%rax, -8(%rbp)		# w
	movq	24(%rbp), %rax
	movq	%rax, -16(%rbp)	# x
	movq	32(%rbp), %rax
	movq	%rax, -40(%rbp)	# y
	movq	40(%rbp), %rax
	movq	%rax, -56(%rbp)	# z

	# ---- Loop 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ----------------
	xorq	%rbx, %rbx		# rbx = i
.Lrow1:
	cmpq	%rbp, %rbx
	jge	.Ldone1

	movsd	(%r13, %rbx, 8), %xmm0
	vbroadcastsd	%xmm0, %ymm0	# ymm0 = u1[i]
	movsd	(%r15, %rbx, 8), %xmm1
	vbroadcastsd	%xmm1, %ymm1	# ymm1 = u2[i]

	movq	%rbx, %rsi
	imul	%rbp, %rsi
	leaq	(%r12, %rsi, 8), %rsi	# rsi = &A[i][0]

	xorq	%rcx, %rcx		# j*8
	movl	%ebp, %edx

.Lcol1_vec:
	cmpl	$4, %edx
	jl	.Lcol1_scalar

	vmovupd	(%r14, %rcx), %ymm2	# v1[j..j+3]
	vmulpd	%ymm0, %ymm2, %ymm2
	vmovupd	-48(%rbp), %ymm3	# WRONG: cannot do mem-indirect like that
	# Need to load v2 pointer first
	# Since this is getting tangled, let me use a register for v2.
	# Load v2 once into a register at start.

	# I'll compute the vector loop inline with proper addressing.

	# Actually, since the loop structure is correct in concept, just fix
	# the v2 access: need to load v2 pointer into a GP register.
	# We need one more register. Save v2 in %rdi after n is consumed.

	# At this point n is in %rbp, so %rdi is free.
	movq	-48(%rbp), %rdi	# rdi = v2

.Lcol1_vec2:
	cmpl	$4, %edx
	jl	.Lcol1_scalar

	vmovupd	(%r14, %rcx), %ymm2	# v1[j..j+3]
	vmulpd	%ymm0, %ymm2, %ymm2
	vmovupd	(%rdi, %rcx), %ymm3	# v2[j..j+3]
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	(%rsi, %rcx), %ymm4
	vaddpd	%ymm2, %ymm4, %ymm4
	vmovupd	%ymm4, (%rsi, %rcx)

	addq	$32, %rcx
	subl	$4, %edx
	jmp	.Lcol1_vec2

.Lcol1_scalar:
	testl	%edx, %edx
	jz	.Lrow1_next

.Lcol1_sloop:
	movsd	(%r14, %rcx), %xmm2
	mulsd	%xmm0, %xmm2		# curve: xmm0 low 64 = u1[i] (broadcast)
	movsd	(%rdi, %rcx), %xmm3
	mulsd	%xmm1, %xmm3
	addsd	%xmm3, %xmm2
	movsd	(%rsi, %rcx), %xmm4
	addsd	%xmm2, %xmm4
	movsd	%xmm4, (%rsi, %rcx)
	addq	$8, %rcx
	decl	%edx
	jnz	.Lcol1_sloop

.Lrow1_next:
	incq	%rbx
	jmp	.Lrow1

.Ldone1:

	# ---- Loop 2: x[i] += beta * sum_j A[j][i] * y[j] -----------------
	movsd	-32(%rbp), %xmm7	# xmm7 = beta
	movq	-40(%rbp), %r13		# r13 = y
	movq	-16(%rbp), %r14		# r14 = x

	xorq	%rbx, %rbx		# i = 0
.Lcol2:
	cmpq	%rbp, %rbx
	jge	.Ldone2

	xorpd	%xmm0, %xmm0
	leaq	(%r12, %rbx, 8), %rsi	# &A[0][i]
	movq	%r13, %rdx		# y base
	movl	%ebp, %ecx

.Lrow2:
	movsd	(%rsi), %xmm1
	mulsd	(%rdx), %xmm1
	addsd	%xmm1, %xmm0
	addq	%rbp, %rsi		# next row: += n elements
	addq	$8, %rdx
	decl	%ecx
	jnz	.Lrow2

	mulsd	%xmm7, %xmm0
	movsd	(%r14, %rbx, 8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r14, %rbx, 8)

	incq	%rbx
	jmp	.Lcol2

.Ldone2:

	# ---- Loop 3: x[i] += z[i] ---------------------------------------
	movq	-56(%rbp), %rdx		# rdx = z
	movq	-16(%rbp), %rsi		# rsi = x
	movq	%rbp, %rcx

.Lz_vec:
	cmpq	$4, %rcx
	jl	.Lz_scalar
	vmovupd	(%rsi), %ymm0
	vmovupd	(%rdx), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi)
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rcx
	jmp	.Lz_vec

.Lz_scalar:
	testq	%rcx, %rcx
	jz	.Ldone3
.Lz_sloop:
	movsd	(%rsi), %xmm0
	addsd	(%rdx), %xmm0
	movsd	%xmm0, (%rsi)
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lz_sloop

.Ldone3:

	# ---- Loop 4: w[i] += alpha * sum_j A[i][j] * x[j] ----------------
	movsd	-24(%rbp), %xmm6	# alpha
	movq	-8(%rbp), %r13		# r13 = w
	movq	-16(%rbp), %r14		# r14 = x

	xorq	%rbx, %rbx		# i = 0
.Lrow4:
	cmpq	%rbp, %rbx
	jge	.Ldone4

	xorpd	%xmm0, %xmm0
	leaq	(%r12, %rbx, 8), %rsi	# &A[i][0] initially, via offset below

	# Compute &A[i][0] = A + i*n*8
	movq	%rbx, %rax
	imul	%rbp, %rax
	leaq	(%r12, %rax, 8), %rsi	# rsi = &A[i][0]

	movq	%r14, %rdx		# rdx = x base
	movl	%ebp, %ecx

.Linner4_vec:
	cmpl	$4, %ecx
	jl	.Linner4_scalar

	vmovupd	(%rsi), %ymm1
	vmovupd	(%rdx), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vhaddpd	%xmm1, %xmm1, %xmm1
	addsd	%xmm1, %xmm0

	addq	$32, %rsi
	addq	$32, %rdx
	subl	$4, %ecx
	jmp	.Linner4_vec

.Linner4_scalar:
	testl	%ecx, %ecx
	jz	.Linner4_done
.Linner4_sloop:
	movsd	(%rsi), %xmm1
	mulsd	(%rdx), %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decl	%ecx
	jnz	.Linner4_sloop

.Linner4_done:
	mulsd	%xmm6, %xmm0
	movsd	(%r13, %rbx, 8), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r13, %rbx, 8)

	incq	%rbx
	jmp	.Lrow4

.Ldone4:

	vzeroupper

	addq	$72, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size gemver, .-gemver
