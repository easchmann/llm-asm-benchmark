	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx		# rows remaining = ni
	movq	%rsi, %r14		# saved nj
	movq	%rdx, %r15		# saved nk
	movq	%rcx, %r12		# current C row base
	movq	%r8, %r13		# walking A pointer

	leaq	0(,%r14,8), %rbp	# B/C row stride in bytes
	movq	%r14, %rdi
	shrq	$2, %rdi		# q = nj / 4
	movq	%r14, %rsi
	andq	$3, %rsi		# r = nj % 4

	vbroadcastsd	%xmm1, %ymm2	# four copies of beta

.Louter_loop:
	# Scale the current C row by beta.
	movq	%r12, %rcx
	movq	%rdi, %r11
	testq	%r11, %r11
	je	.Lscale_tail_init

.Lscale_vector_loop:
	vmovupd	(%rcx), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx)
	addq	$32, %rcx
	decq	%r11
	jne	.Lscale_vector_loop

.Lscale_tail_init:
	movq	%rsi, %r11
	testq	%r11, %r11
	je	.Lscale_done

.Lscale_scalar_loop:
	vmovsd	(%rcx), %xmm5
	vmulsd	%xmm1, %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx)
	addq	$8, %rcx
	decq	%r11
	jne	.Lscale_scalar_loop

.Lscale_done:
	movq	%r15, %rdx		# k iterations remaining = nk
	movq	%r9, %r8		# reset to the first B row

.Lk_loop:
	# t = alpha * A[i,k], with A advancing consecutively.
	vmovsd	(%r13), %xmm3
	addq	$8, %r13
	vmulsd	%xmm3, %xmm0, %xmm3
	vbroadcastsd	%xmm3, %ymm4

	movq	%r12, %rcx		# current C row
	movq	%r8, %r10		# current B row
	movq	%rdi, %r11
	testq	%r11, %r11
	je	.Lacc_tail_init

.Lacc_vector_loop:
	vmovupd	(%rcx), %ymm5
	vmovupd	(%r10), %ymm6
	vmulpd	%ymm6, %ymm4, %ymm6	# t * B
	vaddpd	%ymm6, %ymm5, %ymm5	# C + product
	vmovupd	%ymm5, (%rcx)
	addq	$32, %rcx
	addq	$32, %r10
	decq	%r11
	jne	.Lacc_vector_loop

.Lacc_tail_init:
	movq	%rsi, %r11
	testq	%r11, %r11
	je	.Lacc_done

.Lacc_scalar_loop:
	vmovsd	(%rcx), %xmm5
	vmovsd	(%r10), %xmm6
	vmulsd	%xmm6, %xmm3, %xmm6	# t * B
	vaddsd	%xmm6, %xmm5, %xmm5	# C + product
	vmovsd	%xmm5, (%rcx)
	addq	$8, %rcx
	addq	$8, %r10
	decq	%r11
	jne	.Lacc_scalar_loop

.Lacc_done:
	addq	%rbp, %r8		# next B row
	decq	%rdx
	jne	.Lk_loop

	addq	%rbp, %r12		# next C row
	decq	%rbx
	jne	.Louter_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
