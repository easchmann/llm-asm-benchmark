/*
 * atax:  y[j] accumulated over rows; tmp[i] = row i dot x
 *
 * void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 * System V AMD64: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
 * Leaf function, no calls, no callee-saved registers touched.
 * AVX only (no AVX2/AVX-512 features, no FMA).
 */
	.text
	.globl	atax
	.type	atax, @function
atax:
	/* --- loop invariants ---------------------------------------- */
	/* r11 = row stride / total byte count = 8*n                    */
	/* r10 = vector-loop bound = 8*(n & ~3)                         */
	movq	%rsi, %r11
	shlq	$3, %r11
	movq	%rsi, %r10
	andq	$-4, %r10
	shlq	$3, %r10

	/* --- Phase A: y[0..n-1] = 0 --------------------------------- */
	vxorpd	%ymm4, %ymm4, %ymm4
	xorl	%eax, %eax			/* rax = 8*j */
.Lzero_vec:
	cmpq	%r10, %rax
	jae	.Lzero_scalar
	vmovupd	%ymm4, (%r8,%rax)
	addq	$32, %rax
	jmp	.Lzero_vec
.Lzero_scalar:
	cmpq	%r11, %rax
	jae	.Lzero_done
	vmovsd	%xmm4, (%r8,%rax)
	addq	$8, %rax
	jmp	.Lzero_scalar
.Lzero_done:

	/* --- Phase B: per-row main pass ------------------------------ */
	/* rdi counts rows down; rdx -> A[i][0]; r9 -> tmp[i]           */
.Lrow:
	/* tmp[i] = dot(A[i][0..n-1], x[0..n-1]) */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Ldot_vec:
	cmpq	%r10, %rax
	jae	.Ldot_reduce
	vmovupd	(%rdx,%rax), %ymm1
	vmulpd	(%rcx,%rax), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rax
	jmp	.Ldot_vec
.Ldot_reduce:
	/* horizontal sum of ymm0 -> low lane of xmm0 */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Ldot_scalar:
	cmpq	%r11, %rax
	jae	.Ldot_done
	vmovsd	(%rdx,%rax), %xmm1
	vmulsd	(%rcx,%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rax
	jmp	.Ldot_scalar
.Ldot_done:
	vmovsd	%xmm0, (%r9)			/* tmp[i] */

	/* y[j] += A[i][j] * tmp[i] for all j */
	vbroadcastsd	(%r9), %ymm3		/* tmp[i] in all 4 lanes */
	xorl	%eax, %eax
.Lupd_vec:
	cmpq	%r10, %rax
	jae	.Lupd_scalar
	vmovupd	(%rdx,%rax), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	(%r8,%rax), %ymm1, %ymm1
	vmovupd	%ymm1, (%r8,%rax)
	addq	$32, %rax
	jmp	.Lupd_vec
.Lupd_scalar:
	cmpq	%r11, %rax
	jae	.Lupd_done
	vmovsd	(%rdx,%rax), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	(%r8,%rax), %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%rax)
	addq	$8, %rax
	jmp	.Lupd_scalar
.Lupd_done:

	/* next row */
	addq	%r11, %rdx			/* A row pointer += 8*n */
	addq	$8, %r9				/* tmp pointer    += 8  */
	subq	$1, %rdi
	jne	.Lrow

	/* --- Phase C: clean exit ------------------------------------- */
	vzeroupper
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
