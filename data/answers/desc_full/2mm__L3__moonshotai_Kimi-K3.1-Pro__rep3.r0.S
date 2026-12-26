	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$64, %rsp

	# Save dimensions and arguments.
	movq	%rdi, %r12		# ni
	movq	%rsi, %r13		# nj
	movq	%rdx, %r14		# nk
	movq	%rcx, %r15		# nl
	movq	%r8, %rbx		# tmp
	movq	%r9, 0(%rsp)		# A

	movq	16(%rbp), %rax
	movq	%rax, 8(%rsp)		# B
	movq	24(%rbp), %rax
	movq	%rax, 16(%rsp)		# C
	movq	32(%rbp), %rax
	movq	%rax, 24(%rsp)		# D

	vmovsd	%xmm0, 32(%rsp)		# alpha
	vmovsd	%xmm1, 40(%rsp)		# beta
	vbroadcastsd 32(%rsp), %ymm15

	#
	# tmp[i][j] = sum_k (alpha * A[i][k]) * B[k][j]
	#
	# The k = 0 iteration stores directly into tmp; later iterations
	# accumulate into it. B and the j dimension are accessed contiguously.
	#
	movq	0(%rsp), %r9		# current A element
	movq	%rbx, %r8		# current tmp row
	movq	%r12, %rdi		# rows remaining

.Ltmp_row:
	movq	8(%rsp), %r11		# B, restarted for every A row
	vbroadcastsd (%r9), %ymm1
	addq	$8, %r9
	vmulpd	%ymm15, %ymm1, %ymm1	# broadcast(alpha * A[i][0])

	movq	%r8, %rdx		# current tmp element
	movq	%r13, %rcx		# columns remaining

.Ltmp_first_16:
	cmpq	$16, %rcx
	jb	.Ltmp_first_4
	vmulpd	0(%r11), %ymm1, %ymm2
	vmulpd	32(%r11), %ymm1, %ymm3
	vmulpd	64(%r11), %ymm1, %ymm4
	vmulpd	96(%r11), %ymm1, %ymm5
	vmovupd	%ymm2, 0(%rdx)
	vmovupd	%ymm3, 32(%rdx)
	vmovupd	%ymm4, 64(%rdx)
	vmovupd	%ymm5, 96(%rdx)
	addq	$128, %r11
	addq	$128, %rdx
	subq	$16, %rcx
	jmp	.Ltmp_first_16

.Ltmp_first_4:
	cmpq	$4, %rcx
	jb	.Ltmp_first_scalar
	vmulpd	(%r11), %ymm1, %ymm2
	vmovupd	%ymm2, (%rdx)
	addq	$32, %r11
	addq	$32, %rdx
	subq	$4, %rcx
	jmp	.Ltmp_first_4

.Ltmp_first_scalar:
	testq	%rcx, %rcx
	jz	.Ltmp_first_done
.Ltmp_first_scalar_loop:
	vmovsd	(%r11), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)
	addq	$8, %r11
	addq	$8, %rdx
	decq	%rcx
	jnz	.Ltmp_first_scalar_loop

.Ltmp_first_done:
	movq	%r14, %rsi
	decq	%rsi
	jz	.Ltmp_row_done

	# Remaining k values: tmp += broadcast(alpha*A[i][k]) * B[k][:].
.Ltmp_k:
	vbroadcastsd (%r9), %ymm1
	addq	$8, %r9
	vmulpd	%ymm15, %ymm1, %ymm1

	movq	%r8, %rdx
	movq	%r13, %rcx

.Ltmp_acc_16:
	cmpq	$16, %rcx
	jb	.Ltmp_acc_4
	vmulpd	0(%r11), %ymm1, %ymm2
	vmulpd	32(%r11), %ymm1, %ymm3
	vmulpd	64(%r11), %ymm1, %ymm4
	vmulpd	96(%r11), %ymm1, %ymm5
	vaddpd	0(%rdx), %ymm2, %ymm2
	vaddpd	32(%rdx), %ymm3, %ymm3
	vaddpd	64(%rdx), %ymm4, %ymm4
	vaddpd	96(%rdx), %ymm5, %ymm5
	vmovupd	%ymm2, 0(%rdx)
	vmovupd	%ymm3, 32(%rdx)
	vmovupd	%ymm4, 64(%rdx)
	vmovupd	%ymm5, 96(%rdx)
	addq	$128, %r11
	addq	$128, %rdx
	subq	$16, %rcx
	jmp	.Ltmp_acc_16

.Ltmp_acc_4:
	cmpq	$4, %rcx
	jb	.Ltmp_acc_scalar
	vmulpd	(%r11), %ymm1, %ymm2
	vaddpd	(%rdx), %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx)
	addq	$32, %r11
	addq	$32, %rdx
	subq	$4, %rcx
	jmp	.Ltmp_acc_4

.Ltmp_acc_scalar:
	testq	%rcx, %rcx
	jz	.Ltmp_acc_done
.Ltmp_acc_scalar_loop:
	vmovsd	(%r11), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%rdx), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)
	addq	$8, %r11
	addq	$8, %rdx
	decq	%rcx
	jnz	.Ltmp_acc_scalar_loop

.Ltmp_acc_done:
	decq	%rsi
	jnz	.Ltmp_k

.Ltmp_row_done:
	leaq	(%r8,%r13,8), %r8
	decq	%rdi
	jnz	.Ltmp_row

	#
	# D[i][l] = beta * D[i][l]
	#           + sum_k tmp[i][k] * C[k][l]
	#
	vbroadcastsd 40(%rsp), %ymm15	# broadcast beta
	movq	%rbx, %r9		# current tmp element
	movq	24(%rsp), %r10		# current D row base
	movq	%r12, %rdi		# rows remaining

.Ld_row:
	# Scale the current D row by beta.
	movq	%r10, %rdx
	movq	%r15, %rcx

.Ld_scale_16:
	cmpq	$16, %rcx
	jb	.Ld_scale_4
	vmulpd	0(%rdx), %ymm15, %ymm2
	vmulpd	32(%rdx), %ymm15, %ymm3
	vmulpd	64(%rdx), %ymm15, %ymm4
	vmulpd	96(%rdx), %ymm15, %ymm5
	vmovupd	%ymm2, 0(%rdx)
	vmovupd	%ymm3, 32(%rdx)
	vmovupd	%ymm4, 64(%rdx)
	vmovupd	%ymm5, 96(%rdx)
	addq	$128, %rdx
	subq	$16, %rcx
	jmp	.Ld_scale_16

.Ld_scale_4:
	cmpq	$4, %rcx
	jb	.Ld_scale_scalar
	vmulpd	(%rdx), %ymm15, %ymm2
	vmovupd	%ymm2, (%rdx)
	addq	$32, %rdx
	subq	$4, %rcx
	jmp	.Ld_scale_4

.Ld_scale_scalar:
	testq	%rcx, %rcx
	jz	.Ld_scaled
.Ld_scale_scalar_loop:
	vmovsd	(%rdx), %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)
	addq	$8, %rdx
	decq	%rcx
	jnz	.Ld_scale_scalar_loop

.Ld_scaled:
	movq	16(%rsp), %r11		# restart C for this D row
	movq	%r13, %rsi		# nj products per output element

.Ld_k:
	vbroadcastsd (%r9), %ymm1	# tmp[i][k]
	addq	$8, %r9
	movq	%r10, %rdx		# restart at beginning of D row
	movq	%r15, %rcx

.Ld_acc_16:
	cmpq	$16, %rcx
	jb	.Ld_acc_4
	vmulpd	0(%r11), %ymm1, %ymm2
	vmulpd	32(%r11), %ymm1, %ymm3
	vmulpd	64(%r11), %ymm1, %ymm4
	vmulpd	96(%r11), %ymm1, %ymm5
	vaddpd	0(%rdx), %ymm2, %ymm2
	vaddpd	32(%rdx), %ymm3, %ymm3
	vaddpd	64(%rdx), %ymm4, %ymm4
	vaddpd	96(%rdx), %ymm5, %ymm5
	vmovupd	%ymm2, 0(%rdx)
	vmovupd	%ymm3, 32(%rdx)
	vmovupd	%ymm4, 64(%rdx)
	vmovupd	%ymm5, 96(%rdx)
	addq	$128, %r11
	addq	$128, %rdx
	subq	$16, %rcx
	jmp	.Ld_acc_16

.Ld_acc_4:
	cmpq	$4, %rcx
	jb	.Ld_acc_scalar
	vmulpd	(%r11), %ymm1, %ymm2
	vaddpd	(%rdx), %ymm2, %ymm2
	vmovupd	%ymm2, (%rdx)
	addq	$32, %r11
	addq	$32, %rdx
	subq	$4, %rcx
	jmp	.Ld_acc_4

.Ld_acc_scalar:
	testq	%rcx, %rcx
	jz	.Ld_acc_done
.Ld_acc_scalar_loop:
	vmovsd	(%r11), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%rdx), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx)
	addq	$8, %r11
	addq	$8, %rdx
	decq	%rcx
	jnz	.Ld_acc_scalar_loop

.Ld_acc_done:
	decq	%rsi
	jnz	.Ld_k

	leaq	(%r10,%r15,8), %r10
	decq	%rdi
	jnz	.Ld_row

	vzeroupper
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
