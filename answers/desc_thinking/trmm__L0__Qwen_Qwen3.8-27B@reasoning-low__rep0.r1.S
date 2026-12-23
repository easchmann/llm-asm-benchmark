	.globl trmm
	.type trmm, @function
	.size trmm, .-trmm

trmm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	# Save alpha on stack
	movsd	%xmm0, (%rsp)

	# Setup: r12=m, r13=n, r14=A, r15=B
	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15

	# Precompute strides
	movq	%r12, %r10
	salq	$3, %r10		# r10 = m*8 (A column stride)
	movq	%r13, %r11
	salq	$3, %r11		# r11 = n*8 (B row length in bytes)
	movq	%r13, %rsi
	shrq	$2, %rsi		# rsi = n/4
	salq	$5, %rsi		# rsi = (n/4)*32 (4-wide byte limit)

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

	# k-loop count = m - 1 - i
	movq	%r12, %r9
	subq	$1, %r9
	subq	%rbx, %r9

.Lk_loop:
	testq	%r9, %r9
	jle	.Lk_done

	movsd	(%rcx), %xmm7		# xmm7 = A[k][i]
	vbroadcastsd %xmm7, %ymm7	# broadcast scalar to ymm7

	# --- j-loop: 4-wide vector part ---
	xorq	%r8, %r8
	testq	%rsi, %rsi
	jz	.Lj_scalar

.Lj_vec:
	cmpq	%r8, %rsi
	jge	.Lj_scalar
	vmulpd	%ymm7, (%rdx, %r8), %ymm0
	vaddpd	%ymm0, (%rax, %r8), %ymm0
	vmovupd	%ymm0, (%rax, %r8)
	addq	$32, %r8
	jmp	.Lj_vec

	# --- j-loop: scalar tail ---
.Lj_scalar:
.Lj_scalar_loop:
	cmpq	%r8, %r11
	jge	.Lk_next
	movsd	(%rdx, %r8), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	%xmm0, (%rax, %r8)
	addq	$8, %r8
	jmp	.Lj_scalar_loop

.Lk_next:
	addq	%r10, %rcx		# advance A pointer by m*8
	addq	%r11, %rdx		# advance B row pointer by n*8
	decq	%r9
	jmp	.Lk_loop

.Lk_done:
	# --- Scale row i by alpha ---
	movsd	(%rsp), %xmm6
	vbroadcastsd %xmm6, %ymm6

	xorq	%r8, %r8
	testq	%rsi, %rsi
	jz	.Lscale_scalar

.Lscale_vec:
	cmpq	%r8, %rsi
	jge	.Lscale_scalar
	vmulpd	(%rax, %r8), %ymm6, %ymm0
	vmovupd	%ymm0, (%rax, %r8)
	addq	$32, %r8
	jmp	.Lscale_vec

.Lscale_scalar:
.Lscale_scalar_loop:
	cmpq	%r8, %r11
	jge	.Louter_next
	mulsd	(%rax, %r8), %xmm6
	movsd	%xmm6, (%rax, %r8)
	addq	$8, %r8
	jmp	.Lscale_scalar_loop

.Louter_next:
	incq	%rbx
	jmp	.Louter

.Ldone:
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
