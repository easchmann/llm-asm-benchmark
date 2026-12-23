/*
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A);
 *
 * x1[i] += sum_j A[i*n + j] * y_1[j]        (pass 1, row-major, contiguous)
 * x2[i] += sum_j A[j*n + i] * y_2[j]        (pass 2, blocked over columns)
 *
 * System V AMD64 ABI, GNU as, AT&T syntax.  SSE2 / AVX / AVX2 only.
 */

	.text
	.p2align 4
	.globl	mvt
	.type	mvt, @function
mvt:
	/* ---------------- prologue ---------------- */
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp		/* keep %rsp 16-byte aligned */

	movq	%rdi, %r12		/* n          */
	movq	%rsi, %r14		/* x1         */
	movq	%rdx, %r15		/* x2         */
	movq	%rcx, %rbx		/* y_1        */
	movq	%r8,  %rbp		/* y_2        */
	movq	%r9,  %r13		/* A          */

	leaq	(,%r12,8), %rax		/* row stride in bytes = 8*n */

	testq	%r12, %r12
	jle	Ldone			/* defensive: n <= 0 does nothing */

	/*
	 * ============================================================
	 * PASS 1 : x1[i] += sum_j A[i*n + j] * y_1[j]
	 * Vectorised over j (4 doubles per ymm), unaligned loads.
	 * ============================================================
	 */
	xorl	%r11d, %r11d		/* i = 0                    */
	movq	%r13, %rsi		/* row pointer into A       */
	movq	%r14, %rcx		/* pointer into x1          */

L1_outer:
	vxorpd	%ymm0, %ymm0, %ymm0	/* 4-lane accumulator       */
	vxorpd	%xmm4, %xmm4, %xmm4	/* 2-wide tail accumulator  */
	vxorpd	%xmm5, %xmm5, %xmm5	/* 1-wide tail accumulator  */

	movq	%r12, %rdi
	shrq	$2, %rdi		/* k = n >> 2               */
	movq	%rsi, %rdx		/* row + 32*k               */
	movq	%rbx, %r10		/* y_1 + 32*k               */
	testq	%rdi, %rdi
	jz	L1_tail_setup

L1_vec:
	vmovupd	(%rdx), %ymm1
	vmovupd	(%r10), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rdx
	addq	$32, %r10
	decq	%rdi
	jnz	L1_vec

L1_tail_setup:
	movq	%r12, %rdi
	andq	$3, %rdi		/* r = n & 3                */

	testb	$2, %dil
	je	L1_t1
	vmovupd	(%rdx), %xmm1		/* columns j0, j0+1         */
	vmovupd	(%r10), %xmm2
	vmulpd	%xmm2, %xmm1, %xmm1
	vaddpd	%xmm1, %xmm4, %xmm4
	addq	$16, %rdx
	addq	$16, %r10

L1_t1:
	testb	$1, %dil
	je	L1_reduce
	vmovsd	(%rdx), %xmm1		/* last element j = n-1     */
	vmovsd	(%r10), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm5, %xmm5

L1_reduce:
	/* horizontal sum of the 4 accumulated lanes */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	/* [a0+a2, a1+a3]           */
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	/* all four lanes summed    */

	/* fold the tail partials and the old value of x1[i] */
	vaddsd	%xmm4, %xmm0, %xmm0
	vunpckhpd	%xmm4, %xmm4, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm5, %xmm0, %xmm0
	vaddsd	(%rcx), %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx)

	incq	%r11
	addq	%rax, %rsi		/* next row of A            */
	addq	$8, %rcx		/* next element of x1       */
	cmpq	%r12, %r11
	jl	L1_outer

	/*
	 * ============================================================
	 * PASS 2 : x2[i] += sum_j A[j*n + i] * y_2[j]
	 * Blocked over 4 consecutive columns i; the inner loop runs over
	 * j = 0 .. n-1 and loads the 4 contiguous elements A[j*n + i0..i0+3].
	 * ============================================================
	 */
	movq	%r12, %rdi
	shrq	$2, %rdi		/* number of 4-wide column blocks */
	xorl	%r11d, %r11d		/* block counter b                */
	movq	%r15, %rcx		/* x2 + 32*b                      */
	movq	%r13, %rsi		/* A  + 32*b                      */

L2_outer:
	cmpq	%rdi, %r11
	jge	L2_tail

	vmovupd	(%rcx), %ymm0		/* acc = x2[i0 .. i0+3]           */
	movq	%rsi, %rdx		/* row pointer of the block       */
	movq	%rbp, %r8		/* y_2 pointer                    */
	movq	%r12, %r10		/* j counter = n                  */

L2_inner:
	vmovupd	(%rdx), %ymm1		/* A[j*n + i0 .. i0+3]            */
	vbroadcastsd	(%r8), %ymm2	/* y_2[j] in all four lanes       */
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	%rax, %rdx		/* next matrix row                */
	addq	$8, %r8			/* next y_2 element               */
	decq	%r10
	jnz	L2_inner

	vmovupd	%ymm0, (%rcx)		/* store back x2[i0 .. i0+3]      */
	incq	%r11
	addq	$32, %rcx
	addq	$32, %rsi
	jmp	L2_outer

L2_tail:
	movq	%r12, %r10
	andq	$3, %r10		/* remaining columns = n & 3      */

	testb	$2, %r10b
	je	L2_t1

	/* two leftover columns i0, i0+1 */
	vmovupd	(%rcx), %xmm0
	movq	%rsi, %rdx
	movq	%rbp, %r8
	movq	%r12, %r11
L2_t2j:
	vmovupd	(%rdx), %xmm1
	vmovddup (%r8), %xmm2		/* y_2[j] in both lanes           */
	vmulpd	%xmm2, %xmm1, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	addq	%rax, %rdx
	addq	$8, %r8
	decq	%r11
	jnz	L2_t2j
	vmovupd	%xmm0, (%rcx)
	addq	$16, %rcx
	addq	$16, %rsi

L2_t1:
	testb	$1, %r10b
	je	L2_done

	/* one leftover column */
	vmovsd	(%rcx), %xmm0
	movq	%rsi, %rdx
	movq	%rbp, %r8
	movq	%r12, %r11
L2_t1j:
	vmovsd	(%rdx), %xmm1
	vmovsd	(%r8), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	%rax, %rdx
	addq	$8, %r8
	decq	%r11
	jnz	L2_t1j
	vmovsd	%xmm0, (%rcx)

L2_done:
Ldone:
	vzeroupper

	/* ---------------- epilogue ---------------- */
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mvt, .-mvt
