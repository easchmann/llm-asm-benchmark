/*
 * trmm(m, n, alpha, A, B):  B := alpha * A^T * B
 *
 * System V AMD64:  rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * A is m x m unit lower triangular (row-major), so only A[k][i] for k > i
 * is used and A[i][i] = 1:
 *
 *   B[i][j] = alpha * ( B[i][j] + sum_{k>i} A[k][i] * B[k][j] )
 *
 * Rows of B are processed in increasing i, so the rows k > i that are read
 * are still the original (unmodified) ones and the update is done in place.
 */

	.file	"trmm.S"
	.text
	.globl	trmm
	.type	trmm, @function

trmm:
	pushq	%rbx
	pushq	%r12

	vbroadcastsd	%xmm0, %ymm0		# ymm0 = alpha in every lane
						# (xmm0 lane 0 still holds alpha)
	movq		%rcx, %r8		# r8  = pointer to row i of B
	movq		%rsi, %r12
	andq		$-4, %r12		# r12 = n & -4
	xorq		%r9, %r9		# r9  = i = 0

	.p2align 4
.Lrow:
	cmpq		%rdi, %r9
	jge		.Ldone

	/* ---- r10 = &B[i+1][0], r11 = m-i-1, rax = &A[i+1][i] ---- */
	leaq		(%r8,%rsi,8), %r10	# r10 = &B[i+1][0]
	movq		%rdi, %r11
	subq		%r9, %r11
	decq		%r11			# r11 = m - i - 1  (k-loop count)
	jle		.Lscale			# no rows k > i -> just scale

	movq		%r9, %rax
	imulq		%rdi, %rax		# i*m
	addq		%rdi, %rax		# i*m + m
	addq		%r9, %rax		# (i+1)*m + i
	leaq		(%rdx,%rax,8), %rax	# rax = &A[i+1][i]

	.p2align 4
.Lkloop:
	vbroadcastsd	(%rax), %ymm2		# ymm2 = A[k][i] (all lanes)

	xorq		%rbx, %rbx		# rbx = j = 0
	leaq		-8(%r12), %rcx		# limit for 8-wide blocks
	cmpq		%rcx, %rbx
	jg		.Lk4			# fewer than 8 vector elements

	.p2align 4
.Lk8:					/* 8 doubles per iteration */
	vmovups		(%r10,%rbx,8), %ymm3
	vmovups		(%r8,%rbx,8), %ymm4
	vmulpd		%ymm3, %ymm2, %ymm3
	vaddpd		%ymm3, %ymm4, %ymm4
	vmovups		%ymm4, (%r8,%rbx,8)

	vmovups		32(%r10,%rbx,8), %ymm3
	vmovups		32(%r8,%rbx,8), %ymm4
	vmulpd		%ymm3, %ymm2, %ymm3
	vaddpd		%ymm3, %ymm4, %ymm4
	vmovups		%ymm4, 32(%r8,%rbx,8)

	addq		$8, %rbx
	cmpq		%rcx, %rbx
	jle		.Lk8

.Lk4:					/* one 4-wide block, if any */
	cmpq		%r12, %rbx
	jge		.Lksc
	vmovups		(%r10,%rbx,8), %ymm3
	vmovups		(%r8,%rbx,8), %ymm4
	vmulpd		%ymm3, %ymm2, %ymm3
	vaddpd		%ymm3, %ymm4, %ymm4
	vmovups		%ymm4, (%r8,%rbx,8)
	addq		$4, %rbx

.Lksc:					/* scalar tail, j < n */
	cmpq		%rsi, %rbx
	jge		.Lknext
.Lksc_loop:
	vmovsd		(%r10,%rbx,8), %xmm3
	vmulsd		%xmm2, %xmm3, %xmm3
	vmovsd		(%r8,%rbx,8), %xmm4
	vaddsd		%xmm3, %xmm4, %xmm4
	vmovsd		%xmm4, (%r8,%rbx,8)
	incq		%rbx
	cmpq		%rsi, %rbx
	jl		.Lksc_loop

.Lknext:
	leaq		(%r10,%rsi,8), %r10	# next row of B (stride 8*n)
	leaq		(%rax,%rdi,8), %rax	# next row of A (stride 8*m)
	decq		%r11
	jnz		.Lkloop

	/* ---- scale row i by alpha ---- */
.Lscale:
	xorq		%rbx, %rbx
	cmpq		%r12, %rbx
	jge		.Lssc

	.p2align 4
.Ls4:
	vmovups		(%r8,%rbx,8), %ymm4
	vmulpd		%ymm0, %ymm4, %ymm4
	vmovups		%ymm4, (%r8,%rbx,8)
	addq		$4, %rbx
	cmpq		%r12, %rbx
	jl		.Ls4

.Lssc:
	cmpq		%rsi, %rbx
	jge		.Lnextrow
.Lssc_loop:
	vmovsd		(%r8,%rbx,8), %xmm4
	vmulsd		%xmm0, %xmm4, %xmm4
	vmovsd		%xmm4, (%r8,%rbx,8)
	incq		%rbx
	cmpq		%rsi, %rbx
	jl		.Lssc_loop

.Lnextrow:
	incq		%r9			# i++
	leaq		(%r8,%rsi,8), %r8	# next row of B
	jmp		.Lrow

.Ldone:
	vzeroupper
	popq		%r12
	popq		%rbx
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
