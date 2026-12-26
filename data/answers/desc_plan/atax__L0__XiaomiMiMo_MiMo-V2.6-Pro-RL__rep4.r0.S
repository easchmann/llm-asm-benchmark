/*
 * atax.S  --  x86-64 / AVX implementation of
 *
 *   void atax(long m, long n, const double *A, const double *x,
 *             double *y, double *tmp);
 *
 *   for (j = 0; j < n; j++)              y[j] = 0.0;
 *   for (i = 0; i < m; i++) {
 *       tmp[i] = 0.0;
 *       for (j = 0; j < n; j++)          tmp[i] += A[i*n+j] * x[j];
 *       for (j = 0; j < n; j++)          y[j]   += A[i*n+j] * tmp[i];
 *   }
 *
 * A is m x n row-major (element (i,j) is A[i*n+j]), x/y have n elements,
 * tmp has m elements.  No arrays overlap, m >= 1, n >= 1.
 *
 * GNU assembler, AT&T syntax, System V AMD64 ABI.  No calls are made.
 *
 * Vectorization: one loop over the rows; inside each row a unit-stride
 * 4-double (256 bit) vector pair-unrolled loop, one optional 4-double block,
 * then 2-double (128 bit) / 1-double (64 bit) tail blocks for the n%4
 * remainder.  All accesses stay inside the declared arrays.
 *
 * The dot product is summed with several partial accumulators, so its
 * rounding order may differ from the strict sequential C order in the last
 * ulp; the y update is order preserving (rows in increasing i).
 *
 * Only AVX-class (therefore also SSE2-capable) instructions are used; no
 * FMA, no AVX-512, no calls, no stack frame beyond the saved registers.
 */

	.text
	.p2align 4
	.globl	atax
	.type	atax, @function
atax:
	/* ---- save the callee-saved GPRs we use ------------------------- */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* ---- on entry: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp -------- */
	movq	%rcx, %rbx		/* X0 = x (never changes)           */
	movq	%r8, %rbp		/* Y0 = y (never changes)           */
	movq	%rdx, %r12		/* AR = A row pointer               */
	movq	%r9, %r14		/* TP = tmp[i] pointer              */

	leaq	(,%rsi,8), %r13		/* RSB = 8*n  (row stride, bytes)   */
	movq	%r13, %r15
	andq	$-32, %r15		/* VB = RSB & ~31 = 32*floor(n/4)   */
	movq	%r13, %r8
	andq	$-64, %r8		/* UB = RSB & ~63 = 64*floor(n/8)   */
	movq	%r13, %r9
	andq	$31, %r9		/* TB = RSB & 31 = 8*(n & 3)        */
	/* rdi is still m (row counter)                                   */

	/* ================================================================
	 * PHASE A : y[0 .. n-1] = 0.0      (exactly 8*n bytes are written)
	 * ================================================================ */
	vxorpd	%ymm0, %ymm0, %ymm0		/* the value 0.0            */
	movq	%rbp, %rax			/* PY = Y0                  */
	testq	%r15, %r15			/* any 4-double chunk?      */
	je	.Lz_tail
	leaq	(%rbp,%r15), %rsi		/* end = Y0 + VB            */
	.p2align 4
.Lz_vec:
	vmovupd	%ymm0, (%rax)			/* store 4 zeros            */
	addq	$32, %rax
	cmpq	%rsi, %rax
	jne	.Lz_vec
.Lz_tail:
	testq	$16, %r9			/* 2 remaining doubles?     */
	je	.Lz_s
	vmovupd	%xmm0, (%rax)			/* store 2 zeros            */
	addq	$16, %rax
.Lz_s:
	testq	$8, %r9				/* 1 remaining double?      */
	je	.Lz_done
	vmovsd	%xmm0, (%rax)			/* store 1 zero             */
.Lz_done:

	/* ================================================================
	 * PHASE B : for i = 0 .. m-1   (m >= 1 -> do/while on %rdi)
	 * ================================================================ */
	.p2align 4
.Lrow:

	/* ----------------------------------------------------------------
	 * pass 1 : tmp[i] = sum_j A[i*n+j] * x[j]
	 *   %rcx = PA walking pointer along the A row
	 *   %rdx = PX walking pointer along x
	 *   %rsi = AR + UB = end of the pair-unrolled part
	 *   ymm0/ymm1 = two independent 4-lane vector accumulators
	 *   xmm12     = accumulator of the 2-double tail block
	 *   xmm13     = accumulator of the 1-double tail block
	 * ---------------------------------------------------------------- */
	movq	%r12, %rcx			/* PA = AR                  */
	movq	%rbx, %rdx			/* PX = X0                  */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%xmm12, %xmm12, %xmm12
	vxorpd	%xmm13, %xmm13, %xmm13
	leaq	(%r12,%r8), %rsi		/* end = AR + UB            */
	cmpq	%rsi, %rcx
	je	.Lp1_mid
	.p2align 4
.Lp1_pair:
	vmovupd	(%rcx), %ymm2			/* A row, 4 elements        */
	vmovupd	32(%rcx), %ymm3			/* A row, next 4 elements   */
	vmovupd	(%rdx), %ymm4			/* x, 4 elements            */
	vmovupd	32(%rdx), %ymm5			/* x, next 4 elements       */
	vmulpd	%ymm4, %ymm2, %ymm6
	vmulpd	%ymm5, %ymm3, %ymm7
	vaddpd	%ymm6, %ymm0, %ymm0
	vaddpd	%ymm7, %ymm1, %ymm1
	addq	$64, %rcx
	addq	$64, %rdx
	cmpq	%rsi, %rcx
	jne	.Lp1_pair

	/* one optional 4-double block: present iff VB != UB, i.e. n%8 in 4..7 */
.Lp1_mid:
	cmpq	%r8, %r15
	je	.Lp1_tail
	vmovupd	(%rcx), %ymm2
	vmovupd	(%rdx), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %rcx
	addq	$32, %rdx

	/* tail : n&3 == 2 or 3 -> one 2-double block ................. */
.Lp1_tail:
	testq	$16, %r9
	je	.Lp1_s
	vmovupd	(%rcx), %xmm4			/* unaligned 16-byte load   */
	vmovupd	(%rdx), %xmm5
	vmulpd	%xmm5, %xmm4, %xmm4
	vaddpd	%xmm4, %xmm12, %xmm12
	addq	$16, %rcx
	addq	$16, %rdx
	/* tail : n&3 == 1 or 3 -> one scalar ........................ */
.Lp1_s:
	testq	$8, %r9
	je	.Lp1_red
	vmovsd	(%rcx), %xmm4			/* 64-bit load              */
	vmovsd	(%rdx), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm13, %xmm13

	/* ---- horizontal reduction: lane 0 = tmp[i] ------------------ */
.Lp1_red:
	vaddpd	%ymm1, %ymm0, %ymm0		/* merge the two chains     */
	vextractf128	$1, %ymm0, %xmm1	/* high 4 lanes -> xmm1     */
	vaddpd	%xmm1, %xmm0, %xmm0		/* xmm0[0]=s0+s2, [1]=s1+s3 */
	vaddpd	%xmm12, %xmm0, %xmm0		/* add 2-double tail        */
	vaddsd	%xmm13, %xmm0, %xmm0		/* add 1-double tail        */
	vunpckhpd	%xmm0, %xmm0, %xmm1	/* xmm1[0] = xmm0[1]        */
	vaddsd	%xmm1, %xmm0, %xmm0		/* lane 0 = total           */
	vmovsd	%xmm0, (%r14)			/* tmp[i] = s               */

	/* ----------------------------------------------------------------
	 * pass 2 : y[j] += A[i*n+j] * tmp[i]
	 *   s is already in xmm0.L; broadcast it to 2 and 4 lanes.
	 *   %rcx = PA (restart at AR), %rdx = PY walking pointer along y
	 * ---------------------------------------------------------------- */
	vmovddup	%xmm0, %xmm11		/* [s,s]  (register source) */
	vinsertf128	$1, %xmm11, %ymm11, %ymm11	/* [s,s,s,s]      */
	movq	%r12, %rcx			/* PA = AR                  */
	movq	%rbp, %rdx			/* PY = Y0                  */
	leaq	(%r12,%r8), %rsi		/* end = AR + UB            */
	cmpq	%rsi, %rcx
	je	.Lp2_mid
	.p2align 4
.Lp2_pair:
	vmovupd	(%rcx), %ymm2
	vmovupd	32(%rcx), %ymm3
	vmovupd	(%rdx), %ymm4
	vmovupd	32(%rdx), %ymm5
	vmulpd	%ymm11, %ymm2, %ymm6
	vmulpd	%ymm11, %ymm3, %ymm7
	vaddpd	%ymm6, %ymm4, %ymm4
	vaddpd	%ymm7, %ymm5, %ymm5
	vmovupd	%ymm4, (%rdx)			/* store back in place      */
	vmovupd	%ymm5, 32(%rdx)
	addq	$64, %rcx
	addq	$64, %rdx
	cmpq	%rsi, %rcx
	jne	.Lp2_pair

.Lp2_mid:
	cmpq	%r8, %r15			/* one extra 4-double block? */
	je	.Lp2_tail
	vmovupd	(%rcx), %ymm2
	vmovupd	(%rdx), %ymm4
	vmulpd	%ymm11, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	vmovupd	%ymm4, (%rdx)
	addq	$32, %rcx
	addq	$32, %rdx

.Lp2_tail:
	testq	$16, %r9			/* 2-double tail            */
	je	.Lp2_s
	vmovupd	(%rcx), %xmm4
	vmovupd	(%rdx), %xmm5
	vmulpd	%xmm11, %xmm4, %xmm4
	vaddpd	%xmm4, %xmm5, %xmm5
	vmovupd	%xmm5, (%rdx)			/* 16-byte store            */
	addq	$16, %rcx
	addq	$16, %rdx
.Lp2_s:
	testq	$8, %r9				/* 1-double tail            */
	je	.Lrow_end
	vmovsd	(%rcx), %xmm4
	vmulsd	%xmm11, %xmm4, %xmm4		/* uses xmm11[0] = s        */
	vmovsd	(%rdx), %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%rdx)			/* 8-byte store             */

	/* ---- next row / next tmp element ---------------------------- */
.Lrow_end:
	addq	%r13, %r12			/* AR += 8*n                */
	addq	$8, %r14			/* TP += 8                  */
	decq	%rdi
	jne	.Lrow

	/* ---- epilogue ----------------------------------------------- */
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	atax, .-atax
	.section .note.GNU-stack,"",@progbits
