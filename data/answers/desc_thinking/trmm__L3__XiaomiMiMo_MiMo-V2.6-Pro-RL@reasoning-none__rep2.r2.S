// TRMM: B = alpha * A^T * B
// A: m x m, unit lower triangular, row-major
// B: m x n, row-major
// System V AMD64 ABI:
//   rdi = m, rsi = n, xmm0 = alpha, rcx = A, r8 = B

	.text
	.globl trmm
	.type trmm, @function
trmm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi
	jle	.L_ret
	testq	%rsi, %rsi
	jle	.L_ret

	movq	%rdi, %r12		// r12 = m
	movq	%rsi, %r13		// r13 = n

	movq	%rsi, %rax
	shlq	$3, %rax
	movq	%rax, %r10		// r10 = rowB = n*8

	movq	%rdi, %rax
	shlq	$3, %rax
	movq	%rax, %r11		// r11 = rowA = m*8

	vbroadcastsd	%xmm0, %ymm15

	// Scale B by alpha
	movq	%rdi, %rax
	imulq	%rsi, %rax
	movq	%r8, %rdx

.L_scale_blk:
	cmpq	$4, %rax
	jl	.L_scale_rem
	vmovupd	(%rdx), %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)
	addq	$32, %rdx
	subq	$4, %rax
	jmp	.L_scale_blk

.L_scale_rem:
	testq	%rax, %rax
	jz	.L_scale_done
	vmovsd	(%rdx), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)
	addq	$8, %rdx
	decq	%rax
	jmp	.L_scale_rem

.L_scale_done:

	// Vectorized column blocks (j_blk = 0, 4, 8, ...)
	xorq	%r15, %r15

.L_B_loop:
	movq	%r13, %rax
	subq	%r15, %rax
	cmpq	$4, %rax
	jl	.L_B_rem

	movq	%r12, %r14
	decq	%r14			// r14 = i = m-1

.L_i_loop:
	// rbx = &B[i][j_blk]
	movq	%r14, %rdx
	imulq	%r10, %rdx
	leaq	(%r8, %r15, 8), %rbx
	addq	%rdx, %rbx
	// ymm2 = B[i][j_blk..j_blk+3]
	vmovupd	(%rbx), %ymm2

	// rbp = &A[i][0]
	movq	%r14, %rbp
	imulq	%r11, %rbp
	addq	%rcx, %rbp

	xorq	%rdx, %rdx		// k = 0

.L_k_loop:
	cmpq	%r14, %rdx
	jge	.L_i_end

	// broadcast A[i][k] into ymm3
	vbroadcastsd	(%rbp, %rdx, 8), %ymm3

	// rbx = &B[k][j_blk]
	movq	%rdx, %rbx
	imulq	%r10, %rbx
	leaq	(%r8, %r15, 8), %rax
	addq	%rax, %rbx

	// B[k][j_blk..] += A[i][k] * B[i][j_blk..]
	vmovupd	(%rbx), %ymm5
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm5, %ymm5
	vmovupd	%ymm5, (%rbx)

	incq	%rdx
	jmp	.L_k_loop

.L_i_end:
	decq	%r14
	cmpq	$1, %r14
	jge	.L_i_loop

	addq	$4, %r15
	jmp	.L_B_loop

	// Remaining columns
.L_B_rem:
	cmpq	%r13, %r15
	jge	.L_ret

	movq	%r12, %r14
	decq	%r14			// i = m-1

.L_i_rem_loop:
	// load B[i][j] into xmm0
	movq	%r14, %rdx
	imulq	%r10, %rdx
	addq	%r8, %rdx
	vmovsd	(%rdx, %r15, 8), %xmm0

	// rbp = &A[i][0]
	movq	%r14, %rbp
	imulq	%r11, %rbp
	addq	%rcx, %rbp

	xorq	%rax, %rax		// k = 0

.L_k_rem_loop:
	cmpq	%r14, %rax
	jge	.L_i_rem_end

	// t = A[i][k] * B[i][j]
	vmovsd	(%rbp, %rax, 8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1

	// B[k][j] += t
	movq	%rax, %rdx
	imulq	%r10, %rdx
	addq	%r8, %rdx
	vmovsd	(%rdx, %r15, 8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx, %r15, 8)

	incq	%rax
	jmp	.L_k_rem_loop

.L_i_rem_end:
	decq	%r14
	cmpq	$1, %r14
	jge	.L_i_rem_loop

	incq	%r15
	jmp	.L_B_rem

.L_ret:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.section .note.GNU-stack,"",@progbits
