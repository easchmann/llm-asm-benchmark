// trmm: C = alpha * A^T * B
// A is unit lower triangular (m x m, row-major)
// B is m x n (row-major), overwritten with result.
// System V AMD64 ABI:
// rdi = m, rsi = n, xmm0 = alpha, rcx = A, r8 = B

	.text
	.globl trmm
	.type trmm, @function
trmm:
	// Save callee-saved registers
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	// Early return if m <= 0 or n <= 0
	testq	%rdi, %rdi
	jle	.L_ret
	testq	%rsi, %rsi
	jle	.L_ret

	movq	%rdi, %r10		// r10 = m
	movq	%rsi, %r9		// r9 = n

	// r12 = n * 8 (row stride in bytes)
	movq	%rsi, %r12
	shlq	$3, %r12

	// Broadcast alpha to ymm15
	vbroadcastsd	%xmm0, %ymm15

	// ---------------------------------------------------------------
	// Scale B by alpha: B[k][j] *= alpha for all k in [0,m), j in [0,n)
	// Total elements = m * n
	// ---------------------------------------------------------------
	movq	%r10, %rax
	imulq	%r9, %rax		// rax = m * n
	movq	%r8, %rdx		// rdx = pointer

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
	// ---------------------------------------------------------------
	// Main TRMM update loop
	// For j_blk = 0 to n-1 step 4:
	//   For i = m-1 down to 1:
	//     ym_bi = B[i][j_blk]
	//     For k = 0 to i-1:
	//       B[k][j_blk] += ym_bi * A[i][k]
	// ---------------------------------------------------------------

	xorq	%r15, %r15		// r15 = j_blk

.L_B_loop:
	movq	%r9, %rdx
	subq	%r15, %rdx
	cmpq	$4, %rdx
	jl	.L_B_rem

	// i = m-1 down to 1
	movq	%r10, %r13
	decq	%r13

.L_i_loop:
	// rax = &B[i][j_blk] = r8 + i*(n*8) + j_blk*8
	movq	%r13, %rdx
	imulq	%r12, %rdx
	leaq	(%r8, %r15, 8), %rax
	addq	%rdx, %rax
	vmovupd	(%rax), %ymm2		// ymm2 = B[i][j_blk : j_blk+4]

	// r14 = &A[i][0]
	movq	%r10, %rdx
	shlq	$3, %rdx		// rdx = m * 8
	imulq	%r13, %rdx
	leaq	(%rcx, %rdx), %r14

	// rbx = &B[0][j_blk]
	leaq	(%r8, %r15, 8), %rbx

	xorl	%eax, %eax		// k = 0

.L_k_loop:
	movq	%r13, %rdx
	subq	%rax, %rdx
	cmpq	$2, %rdx
	jl	.L_k_rem

	// Process 2 k's
	vbroadcastsd	(%r14, %rax, 8), %ymm3
	vbroadcastsd	8(%r14, %rax, 8), %ymm4

	movq	%rax, %rdx
	imulq	%r12, %rdx
	addq	%rbx, %rdx

	vmovupd	(%rdx), %ymm5
	vmovupd	(%rdx, %r12), %ymm6

	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm5, %ymm5
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm6, %ymm6

	vmovupd	%ymm5, (%rdx)
	vmovupd	%ymm6, (%rdx, %r12)

	addq	$2, %rax
	jmp	.L_k_loop

.L_k_rem:
	cmpq	%r13, %rax
	jge	.L_i_end

	vbroadcastsd	(%r14, %rax, 8), %ymm3
	imulq	%r12, %rax
	addq	%rbx, %rax
	vmovupd	(%rax), %ymm5
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm5, %ymm5
	vmovupd	%ymm5, (%rax)

.L_i_end:
	decq	%r13
	cmpq	$1, %r13
	jge	.L_i_loop

	addq	$4, %r15
	jmp	.L_B_loop

	// ---------------------------------------------------------------
	// Remainder columns (1, 2, or 3 remaining)
	// Process them one at a time using scalar code.
	// ---------------------------------------------------------------
.L_B_rem:
	cmpq	%r9, %r15
	jge	.L_ret

.L_j_rem_loop:
	cmpq	%r9, %r15
	jge	.L_ret

	movq	%r10, %r13
	decq	%r13

.L_i_rem_loop:
	// Load xmm0 = B[i][j] = *(r8 + i*r12 + j*8)
	movq	%r13, %rdx
	imulq	%r12, %rdx
	addq	%r8, %rdx
	vmovsd	(%rdx, %r15, 8), %xmm0

	// r14 = &A[i][0]
	movq	%r10, %rax
	shlq	$3, %rax
	imulq	%r13, %rax
	leaq	(%rcx, %rax), %r14

	xorl	%ebx, %ebx		// k = 0

.L_k_rem_loop:
	cmpl	%r13d, %ebx
	jge	.L_i_rem_end

	vmovsd	(%r14, %rbx, 8), %xmm1

	movq	%rbx, %rbp
	imulq	%r12, %rbp
	addq	%r8, %rbp

	vmovsd	(%rbp, %r15, 8), %xmm2

	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2

	vmovsd	%xmm2, (%rbp, %r15, 8)

	incl	%ebx
	jmp	.L_k_rem_loop

.L_i_rem_end:
	decq	%r13
	cmpq	$1, %r13
	jge	.L_i_rem_loop

	incq	%r15
	jmp	.L_j_rem_loop

.L_ret:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.section .note.GNU-stack,"",@progbits
