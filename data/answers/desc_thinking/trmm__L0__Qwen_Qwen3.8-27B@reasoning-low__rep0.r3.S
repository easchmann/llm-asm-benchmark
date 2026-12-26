	.globl trmm
	.type trmm, @function
	.size trmm, .-trmm

trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	subq	$16, %rsp

	# Save alpha at -8(%rsp)
	movsd	%xmm0, -8(%rsp)

	# r12=m, r13=n, r14=A, r15=B
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15

	# r10 = n*8 (B row stride in bytes)
	movq	%r13, %r10
	salq	$3, %r10

	# r11 = m*8 (A column stride in bytes)
	movq	%r12, %r11
	salq	$3, %r11

	# vec_count = n/4, store at -16(%rsp)
	movq	%r13, %r9
	shrq	$2, %r9
	movq	%r9, -16(%rsp)

	# i = 0
	xorq	%rbx, %rbx

.Louter:
	cmpq	%rbx, %r12
	jge	.Ldone

	# rax = &B[i][0]
	movq	%rbx, %rax
	imulq	%r13, %rax
	salq	$3, %rax
	addq	%r15, %rax

	# rcx = &A[(i+1)*m + i]
	leaq	1(%rbx), %rcx
	imulq	%r12, %rcx
	addq	%rbx, %rcx
	salq	$3, %rcx
	addq	%r14, %rcx

	# rdx = &B[i+1][0]
	leaq	1(%rbx), %rdx
	imulq	%r13, %rdx
	salq	$3, %rdx
	addq	%r15, %rdx

	# k remaining = m - 1 - i
	movq	%r12, %r9
	subq	$1, %r9
	subq	%rbx, %r9

.Lk_loop:
	testq	%r9, %r9
	jle	.Lk_done

	movsd	(%rcx), %xmm7
	vbroadcastsd %xmm7, %ymm7

	# j-loop setup: rsi into B[i] row, rdi into B[k] row
	movq	%rax, %rsi
	movq	%rdx, %rdi
	movq	-16(%rsp), %r8		# r8 = vec_count = n/4

.Lj_vec:
	testq	%r8, %r8
	jle	.Lj_scalar
	vmovupd	(%rdi), %ymm1
	vmulpd	%ymm7, %ymm1, %ymm0
	vmovupd	(%rsi), %ymm1
	vaddpd	%ymm0, %ymm1, %ymm0
	vmovupd	%ymm0, (%rsi)
	addq	$32, %rsi
	addq	$32, %rdi
	decq	%r8
	jmp	.Lj_vec

.Lj_scalar:
	# r8 = end pointer of B[i] row
	leaq	(%rax, %r10), %r8

.Lj_scalar_loop:
	cmpq	%rsi, %r8
	jge	.Lk_next
	movsd	(%rdi), %xmm1
	mulsd	%xmm7, %xmm1
	movsd	(%rsi), %xmm0
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%rsi)
	addq	$8, %rsi
	addq	$8, %rdi
	jmp	.Lj_scalar_loop

.Lk_next:
	addq	%r11, %rcx
	addq	%r10, %rdx
	decq	%r9
	jmp	.Lk_loop

.Lk_done:
	# Scale B[i] row by alpha
	movsd	-8(%rsp), %xmm6
	vbroadcastsd %xmm6, %ymm6

	movq	%rax, %rsi
	leaq	(%rax, %r10), %r8		# r8 = end of row

	movq	-16(%rsp), %r9		# vec_count
.Lscale_vec:
	testq	%r9, %r9
	jle	.Lscale_scalar
	vmovupd	(%rsi), %ymm0
	vmulpd	%ymm6, %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi)
	addq	$32, %rsi
	decq	%r9
	jmp	.Lscale_vec

.Lscale_scalar:
.Lscale_scalar_loop:
	cmpq	%rsi, %r8
	jge	.Louter_next
	movsd	(%rsi), %xmm0
	mulsd	%xmm6, %xmm0
	movsd	%xmm0, (%rsi)
	addq	$8, %rsi
	jmp	.Lscale_scalar_loop

.Louter_next:
	incq	%rbx
	jmp	.Louter

.Ldone:
	addq	$16, %rsp
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
