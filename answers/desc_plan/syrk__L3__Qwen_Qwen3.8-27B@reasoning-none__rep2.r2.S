	.file	"syrk.S"
	.text
	.globl	syrk
	.type	syrk, @function

syrk:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp

	# Args: %rdi=n, %rsi=m, %rdx=alpha(bits), %rcx=beta(bits), %r8=C, %r9=A
	movq	%rdi, %rbx	# rbx = n
	movq	%rsi, %r12	# r12 = m
	movq	%r8, %r13	# r13 = C
	movq	%r9, %r14	# r14 = A
	movq	%rdx, 16(%rsp)	# alpha
	movq	%rcx, 24(%rsp)	# beta

	# m/4 and m%4
	movq	%r12, %r15
	shrq	%r15, 2		# r15 = m/4
	movq	%r12, %rax
	andq	$3, %rax		# rax = m%4
	movq	%rax, 8(%rsp)	# store remainder

	# alpha -> xmm0, beta -> xmm1
	vmovsd	16(%rsp), %xmm0
	vmovsd	24(%rsp), %xmm1

	# i = 0
	movq	$0, %rax	# rax = i (64-bit)

.Louter:
	cmpq	%rbx, %rax
	je	.Ldone

	# j = 0
	movq	$0, %rcx	# rcx = j

.Lmid:
	cmpq	%rax, %rcx
	ja	.Lnext_i

	# Zero accumulator (1 ymm for 4-lane dot product)
	vxorpd	%ymm2, %ymm2, %ymm2	# ymm2 = accumulator

	# ptrA_i = A + i*m*8, ptrA_j = A + j*m*8
	# A[i][0] = A + i*m
	movq	%r12, %r8
	imulq	%rax, %r8		# r8 = i * m
	shlq	$3, %r8		# r8 = i * m * 8
	leaq	(%r14, %r8), %r8	# r8 = &A[i][0]

	# A[j][0] = A + j*m
	movq	%r12, %r9
	imulq	%rcx, %r9		# r9 = j * m
	shlq	$3, %r9		# r9 = j * m * 8
	leaq	(%r14, %r9), %r9	# r9 = &A[j][0]

	# Vector loop
	movq	%r15, %rax	# rax = m/4
	je	.Lrem

.Lvec:
	vmovupd	(%r8), %ymm3
	vmovupd	(%r9), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	addq	$32, %r8
	addq	$32, %r9
	decq	%rax
	jne	.Lvec

	# Remainder
.Lrem:
	movq	8(%rsp), %rax	# rax = m%4
	je	.Ldot_done

.Lrem_loop:
	vmovsd	(%r8), %xmm5
	vmovsd	(%r9), %xmm6
	vmulsd	%xmm5, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm2, %xmm2
	addq	$8, %r8
	addq	$8, %r9
	decq	%rax
	jne	.Lrem_loop

.Ldot_done:
	# Horizontal sum ymm2
	vextractf128	$1, %ymm2, %xmm3	# high 128 bits to xmm3
	vaddpd	%xmm2, %xmm3, %xmm3	# low + high (2 doubles in xmm3)
	# Add the two doubles in xmm3
	movhlps	%xmm3, %xmm3	# Move high 64 bits to low 64 bits, keeping high as well? No.
	# Let's use vpermilps or just extract
	vextractf128	$0, %xmm3, %xmm4	# lower double to xmm4
	vextractf128	$1, %xmm3, %xmm5	# upper double to xmm5
	vaddsd	%xmm4, %xmm5, %xmm5	# scalar dot product in xmm5

	# C[i][j] = alpha*dot + beta*C[i][j]
	# C[i][j] address: C + (i*n + j)*8
	movq	%rbx, %rax
	imulq	%rax, %rax		# rax = i * n (using rax for i, but we need i*n)
	# Wait, rax is i. We need to compute i*n.
	# Let's use a different temp.
	movq	%rax, %r8
	imulq	%rbx, %r8		# r8 = i * n
	addq	%rcx, %r8		# r8 = i*n + j
	shlq	$3, %r8		# r8 = (i*n + j) * 8
	leaq	(%r13, %r8), %r8	# r8 = &C[i][j]

	vmovsd	(%r8), %xmm6
	vmulsd	%xmm0, %xmm5, %xmm5	# alpha * dot
	vmulsd	%xmm1, %xmm6, %xmm6	# beta * C
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	%xmm5, (%r8)

.Lnext_i:
	addq	$1, %rcx
	jmp	.Lmid

.Ldone:
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	syrk, .-syrk
	.section	.note.GNU-stack, "", @progbits
