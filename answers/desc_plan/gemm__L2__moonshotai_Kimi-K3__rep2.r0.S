/* gemm: C = alpha*A*B + beta*C
 *
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * System V AMD64:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
 *   xmm0 = alpha, xmm1 = beta
 *
 * Row-major layout; vectorization along columns of B/C.
 * Uses only SSE2/AVX/AVX2 (no FMA, no AVX-512). No calls.
 */
	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	vbroadcastsd	%xmm0, %ymm14		# ymm14 = alpha in all 4 lanes
	vbroadcastsd	%xmm1, %ymm15		# ymm15 = beta  in all 4 lanes

	leaq	(,%rsi,8), %r15			# r15 = nj*8, row stride of B and C

	xorl	%ebx, %ebx			# rbx = i = 0
	movq	%rcx, %r12			# r12 = crow = C
	movq	%r8,  %r13			# r13 = arow = A

/* ---------------- outer loop over rows i ---------------- */
.Lrow_loop:
	xorl	%r14d, %r14d			# r14 = j0 = 0
	leaq	(%r13,%rdx,8), %r11		# r11 = aend = arow + nk*8

/* ---------------- 16-wide column blocks ---------------- */
.L16_test:
	leaq	16(%r14), %rax			# j0 + 16
	cmpq	%rsi, %rax
	jg	.L16_done			# need j0+16 <= nj

	vxorpd	%ymm0, %ymm0, %ymm0		# four accumulators
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	movq	%r13, %rax			# aptr = arow
	leaq	(%r9,%r14,8), %r10		# bptr = B + j0*8

.L16_k:						# exactly nk iterations (nk >= 1)
	vbroadcastsd	(%rax), %ymm8		# A[i][k] in all lanes
	vmovupd	(%r10), %ymm4
	vmulpd	%ymm8, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	32(%r10), %ymm5
	vmulpd	%ymm8, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmovupd	64(%r10), %ymm6
	vmulpd	%ymm8, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmovupd	96(%r10), %ymm7
	vmulpd	%ymm8, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$8, %rax			# ++k
	addq	%r15, %r10			# next row of B
	cmpq	%r11, %rax
	jb	.L16_k

	/* C = alpha*acc + beta*C for the 4 sub-vectors */
	vmulpd	%ymm14, %ymm0, %ymm0
	vmovupd	(%r12,%r14,8), %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%r12,%r14,8)

	vmulpd	%ymm14, %ymm1, %ymm1
	vmovupd	32(%r12,%r14,8), %ymm5
	vmulpd	%ymm15, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmovupd	%ymm1, 32(%r12,%r14,8)

	vmulpd	%ymm14, %ymm2, %ymm2
	vmovupd	64(%r12,%r14,8), %ymm6
	vmulpd	%ymm15, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vmovupd	%ymm2, 64(%r12,%r14,8)

	vmulpd	%ymm14, %ymm3, %ymm3
	vmovupd	96(%r12,%r14,8), %ymm7
	vmulpd	%ymm15, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3
	vmovupd	%ymm3, 96(%r12,%r14,8)

	addq	$16, %r14
	jmp	.L16_test
.L16_done:

/* ---------------- 4-wide column blocks ---------------- */
.L4_test:
	leaq	4(%r14), %rax			# j0 + 4
	cmpq	%rsi, %rax
	jg	.L4_done			# need j0+4 <= nj

	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%r13, %rax			# aptr = arow
	leaq	(%r9,%r14,8), %r10		# bptr = B + j0*8

.L4_k:
	vbroadcastsd	(%rax), %ymm8
	vmovupd	(%r10), %ymm4
	vmulpd	%ymm8, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	addq	$8, %rax
	addq	%r15, %r10
	cmpq	%r11, %rax
	jb	.L4_k

	vmulpd	%ymm14, %ymm0, %ymm0
	vmovupd	(%r12,%r14,8), %ymm4
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%r12,%r14,8)

	addq	$4, %r14
	jmp	.L4_test
.L4_done:

/* ---------------- 2-wide step (at most once) ---------------- */
	leaq	2(%r14), %rax			# j0 + 2
	cmpq	%rsi, %rax
	jg	.L2_done			# need j0+2 <= nj

	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%r13, %rax			# aptr = arow
	leaq	(%r9,%r14,8), %r10		# bptr = B + j0*8

.L2_k:
	vmovddup	(%rax), %xmm8		# A[i][k] in both lanes
	vmovupd	(%r10), %xmm4
	vmulpd	%xmm8, %xmm4, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm0

	addq	$8, %rax
	addq	%r15, %r10
	cmpq	%r11, %rax
	jb	.L2_k

	vmulpd	%xmm14, %xmm0, %xmm0
	vmovupd	(%r12,%r14,8), %xmm4
	vmulpd	%xmm15, %xmm4, %xmm4
	vaddpd	%xmm4, %xmm0, %xmm0
	vmovupd	%xmm0, (%r12,%r14,8)

	addq	$2, %r14
.L2_done:

/* ---------------- 1-wide step (at most once) ---------------- */
	cmpq	%rsi, %r14
	jge	.L1_done			# need j0 < nj

	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%r13, %rax			# aptr = arow
	leaq	(%r9,%r14,8), %r10		# bptr = B + j0*8

.L1_k:
	vmovsd	(%rax), %xmm8			# A[i][k]
	vmulsd	(%r10), %xmm8, %xmm8		# * B[k][j0]
	vaddsd	%xmm8, %xmm0, %xmm0

	addq	$8, %rax
	addq	%r15, %r10
	cmpq	%r11, %rax
	jb	.L1_k

	vmulsd	%xmm14, %xmm0, %xmm0		# alpha * sum
	vmovsd	(%r12,%r14,8), %xmm4
	vmulsd	%xmm15, %xmm4, %xmm4		# beta * C
	vaddsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, (%r12,%r14,8)
.L1_done:

/* ---------------- next row ---------------- */
	incq	%rbx				# ++i
	addq	%r15, %r12			# crow += nj*8
	leaq	(%r13,%rdx,8), %r13		# arow += nk*8
	cmpq	%rdi, %rbx
	jb	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
