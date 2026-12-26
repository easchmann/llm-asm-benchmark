	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rdi=ni, rsi=nj, rdx=nk, rcx=C, r8=A, r9=B
	movq	%rdi, %r12		# rows remaining
	movq	%rsi, %r13		# nj
	movq	%rdx, %r14		# nk
	movq	%rcx, %r15		# current C row
	movq	%r8, %rbx		# current A element

	movq	%r13, %r11
	shlq	$3, %r11		# row size in bytes: nj * sizeof(double)

	vbroadcastsd	%xmm0, %ymm0	# alpha in every lane, low lane remains alpha
	vbroadcastsd	%xmm1, %ymm1	# beta in every lane, low lane remains beta

	.p2align 4
.Lrow_loop:
	# Scale the current C row by beta.
	movq	%r15, %rdi
	movq	%r13, %rsi
	cmpq	$4, %rsi
	jb	.Lscale_tail_check

	.p2align 4
.Lscale_vector:
	vmovupd	(%rdi), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi)
	addq	$32, %rdi
	subq	$4, %rsi
	cmpq	$4, %rsi
	jae	.Lscale_vector

.Lscale_tail_check:
	testq	%rsi, %rsi
	jz	.Lscale_done

.Lscale_scalar:
	vmovsd	(%rdi), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi)
	addq	$8, %rdi
	decq	%rsi
	jnz	.Lscale_scalar

.Lscale_done:
	movq	%r14, %r10		# k values remaining
	movq	%r9, %rdx		# current B row
	cmpq	$4, %r10
	jb	.Lk1_check

	# Process four k values at once.  This keeps C in a register while
	# applying four successive rank-one updates.
	.p2align 4
.Lk4_loop:
	vmulsd	0(%rbx), %xmm0, %xmm2
	vmulsd	8(%rbx), %xmm0, %xmm5
	vmulsd	16(%rbx), %xmm0, %xmm6
	vmulsd	24(%rbx), %xmm0, %xmm7
	vbroadcastsd	%xmm2, %ymm2
	vbroadcastsd	%xmm5, %ymm5
	vbroadcastsd	%xmm6, %ymm6
	vbroadcastsd	%xmm7, %ymm7

	leaq	(%rdx,%r11), %r8	# B row k+1
	leaq	(%r8,%r11), %rax	# B row k+2
	leaq	(%rax,%r11), %rcx	# B row k+3

	movq	%r15, %rdi
	movq	%r13, %rsi
	cmpq	$4, %rsi
	jb	.Lk4_scalar_check

	.p2align 4
.Lk4_vector:
	vmovupd	(%rdi), %ymm4

	vmovupd	(%rdx), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4

	vmovupd	(%r8), %ymm3
	vmulpd	%ymm3, %ymm5, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4

	vmovupd	(%rax), %ymm3
	vmulpd	%ymm3, %ymm6, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4

	vmovupd	(%rcx), %ymm3
	vmulpd	%ymm3, %ymm7, %ymm3
	vaddpd	%ymm3, %ymm4, %ymm4

	vmovupd	%ymm4, (%rdi)

	addq	$32, %rdx
	addq	$32, %r8
	addq	$32, %rax
	addq	$32, %rcx
	addq	$32, %rdi
	subq	$4, %rsi
	cmpq	$4, %rsi
	jae	.Lk4_vector

.Lk4_scalar_check:
	testq	%rsi, %rsi
	jz	.Lk4_j_done

.Lk4_scalar:
	vmovsd	(%rdi), %xmm4

	vmovsd	(%rdx), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm4, %xmm4

	vmovsd	(%r8), %xmm3
	vmulsd	%xmm3, %xmm5, %xmm3
	vaddsd	%xmm3, %xmm4, %xmm4

	vmovsd	(%rax), %xmm3
	vmulsd	%xmm3, %xmm6, %xmm3
	vaddsd	%xmm3, %xmm4, %xmm4

	vmovsd	(%rcx), %xmm3
	vmulsd	%xmm3, %xmm7, %xmm3
	vaddsd	%xmm3, %xmm4, %xmm4

	vmovsd	%xmm4, (%rdi)

	addq	$8, %rdx
	addq	$8, %r8
	addq	$8, %rax
	addq	$8, %rcx
	addq	$8, %rdi
	decq	%rsi
	jnz	.Lk4_scalar

.Lk4_j_done:
	# rcx now points just beyond B row k+3, hence to B row k+4.
	movq	%rcx, %rdx
	addq	$32, %rbx
	subq	$4, %r10
	cmpq	$4, %r10
	jae	.Lk4_loop

.Lk1_check:
	testq	%r10, %r10
	jz	.Lrow_done

	# Remaining one to three k values.
	.p2align 4
.Lk1_loop:
	vmulsd	(%rbx), %xmm0, %xmm2
	vbroadcastsd	%xmm2, %ymm2

	movq	%r15, %rdi
	movq	%r13, %rsi
	cmpq	$4, %rsi
	jb	.Lk1_scalar_check

	.p2align 4
.Lk1_vector:
	vmovupd	(%rdx), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm3
	vmovupd	(%rdi), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rdi)

	addq	$32, %rdx
	addq	$32, %rdi
	subq	$4, %rsi
	cmpq	$4, %rsi
	jae	.Lk1_vector

.Lk1_scalar_check:
	testq	%rsi, %rsi
	jz	.Lk1_advance

.Lk1_scalar:
	vmovsd	(%rdx), %xmm3
	vmulsd	%xmm3, %xmm2, %xmm3
	vmovsd	(%rdi), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rdi)

	addq	$8, %rdx
	addq	$8, %rdi
	decq	%rsi
	jnz	.Lk1_scalar

.Lk1_advance:
	addq	$8, %rbx
	decq	%r10
	jnz	.Lk1_loop

.Lrow_done:
	addq	%r11, %r15		# next C row
	decq	%r12
	jnz	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
