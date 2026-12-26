/*  void bicg(long m, long n, const double *A, double *s, double *q,
 *            const double *p, const double *r);
 *
 *  A is an n x m matrix in row-major order: element (i,j) is A[i*m + j].
 *  s, p hold m doubles;  q, r hold n doubles.  No arrays overlap.
 *
 *      for (i = 0; i < m; ++i) s[i] = 0.0;
 *      for (i = 0; i < n; ++i) {
 *          q[i] = 0.0;
 *          for (j = 0; j < m; ++j) {
 *              s[j] += r[i] * A[i*m + j];   / * s[j] = s[j] + r[i]*A[..] * /
 *              q[i] += A[i*m + j] * p[j];
 *          }
 *      }
 *
 *  Implementation (SSE2 / AVX / AVX2, System V AMD64 ABI, no calls):
 *    - s[0..m-1] is zeroed with 256-bit stores.
 *    - Each row is walked with 256-bit vectors (4 doubles), an outer
 *      16-element unrolled loop plus a 4-wide and a scalar tail.
 *    - s[j] = s[j] + r[i]*A[..] is done as mul then add (no FMA), therefore
 *      bit-identical to the C source and unchanged in per-element order.
 *    - q[i] is accumulated in four parallel partial sums that are combined
 *      in index order afterwards; only a tiny re-association rounding
 *      difference w.r.t. the strictly sequential sum is possible.
 */

	.text
	.p2align 4,,15
	.globl	bicg
	.type	bicg, @function
bicg:
	/* %rdi = m, %rsi = n, %rdx = A, %rcx = s,
	   %r8  = q, %r9 = p, 8(%rsp) = r                                  */
	leaq	(,%rdi,8), %r11			/* r11 = row stride = 8*m bytes  */

	/* ------------------ 1) s[0 .. m-1] = 0.0 ------------------------- */
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	%rcx, %r10			/* walker over s                 */
	movq	%rdi, %rax			/* remaining elements            */
.Lzero16:
	cmpq	$16, %rax
	jb	.Lzero4
	vmovupd	%ymm0,   (%r10)
	vmovupd	%ymm0, 32(%r10)
	vmovupd	%ymm0, 64(%r10)
	vmovupd	%ymm0, 96(%r10)
	addq	$128, %r10
	subq	$16, %rax
	jmp	.Lzero16
.Lzero4:
	cmpq	$4, %rax
	jb	.Lzero1
	vmovupd	%ymm0, (%r10)
	addq	$32, %r10
	subq	$4, %rax
	jmp	.Lzero4
.Lzero1:
	testq	%rax, %rax
	jz	.Lrowinit
	vmovsd	%xmm0, (%r10)
	addq	$8, %r10
	decq	%rax
	jmp	.Lzero1

	/* ------------------- 2) row loop  i = 0 .. n-1 ------------------- */
.Lrowinit:
	movq	8(%rsp), %r10			/* r10 -> r[i], walks with rows  */
	testq	%rsi, %rsi
	jz	.Ldone

.Lrow:
	vxorpd	%ymm8,  %ymm8,  %ymm8		/* dot product partial sums      */
	vxorpd	%ymm9,  %ymm9,  %ymm9
	vxorpd	%ymm10, %ymm10, %ymm10
	vxorpd	%ymm11, %ymm11, %ymm11
	vxorpd	%xmm12, %xmm12, %xmm12		/* scalar tail sum for q[i]      */
	vbroadcastsd (%r10), %ymm7		/* ymm7 = r[i] in every lane     */
	xorl	%edi, %edi			/* byte offset of j inside row   */

	/* ----- 16 elements (4 vectors) per iteration --------------------- */
.Lv16:
	leaq	128(%rdi), %rax
	cmpq	%r11, %rax
	ja	.Lv4
	vmovupd	  (%rdx,%rdi), %ymm0
	vmovupd	32(%rdx,%rdi), %ymm1
	vmovupd	64(%rdx,%rdi), %ymm2
	vmovupd	96(%rdx,%rdi), %ymm3

	/* s[j] = s[j] + r[i] * A[...]  (4 vectors)                        */
	vmovupd	  (%rcx,%rdi), %ymm6		/* load s                       */
	vmulpd	%ymm7, %ymm0, %ymm4
	vaddpd	%ymm6, %ymm4, %ymm4
	vmovupd	%ymm4,   (%rcx,%rdi)

	vmovupd	32(%rcx,%rdi), %ymm6
	vmulpd	%ymm7, %ymm1, %ymm4
	vaddpd	%ymm6, %ymm4, %ymm4
	vmovupd	%ymm4, 32(%rcx,%rdi)

	vmovupd	64(%rcx,%rdi), %ymm6
	vmulpd	%ymm7, %ymm2, %ymm4
	vaddpd	%ymm6, %ymm4, %ymm4
	vmovupd	%ymm4, 64(%rcx,%rdi)

	vmovupd	96(%rcx,%rdi), %ymm6
	vmulpd	%ymm7, %ymm3, %ymm4
	vaddpd	%ymm6, %ymm4, %ymm4
	vmovupd	%ymm4, 96(%rcx,%rdi)

	/* q[i] += A[...] * p[j]  (4 vectors -> 4 partial sums)            */
	vmulpd	  (%r9,%rdi), %ymm0, %ymm5
	vaddpd	%ymm5, %ymm8, %ymm8
	vmulpd	32(%r9,%rdi), %ymm1, %ymm5
	vaddpd	%ymm5, %ymm9, %ymm9
	vmulpd	64(%r9,%rdi), %ymm2, %ymm5
	vaddpd	%ymm5, %ymm10, %ymm10
	vmulpd	96(%r9,%rdi), %ymm3, %ymm5
	vaddpd	%ymm5, %ymm11, %ymm11

	addq	$128, %rdi
	jmp	.Lv16

	/* ----- remaining 4 elements per iteration ------------------------ */
.Lv4:
	movq	%r11, %rax
	subq	%rdi, %rax			/* remaining bytes in this row   */
.Lv4_loop:
	cmpq	$32, %rax
	jb	.Ls1
	vmovupd	(%rdx,%rdi), %ymm0
	vmovupd	(%rcx,%rdi), %ymm6
	vmulpd	%ymm7, %ymm0, %ymm4
	vaddpd	%ymm6, %ymm4, %ymm4
	vmovupd	%ymm4, (%rcx,%rdi)
	vmulpd	(%r9,%rdi), %ymm0, %ymm5
	vaddpd	%ymm5, %ymm8, %ymm8
	addq	$32, %rdi
	subq	$32, %rax
	jmp	.Lv4_loop

	/* ----- scalar tail (m not divisible by 4) ----------------------- */
.Ls1:
	testq	%rax, %rax
	jz	.Lrowq
.Ls1_loop:
	vmovsd	(%rdx,%rdi), %xmm0
	vmovsd	(%rcx,%rdi), %xmm6
	vmulsd	%xmm7, %xmm0, %xmm4
	vaddsd	%xmm6, %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rdi)
	vmulsd	(%r9,%rdi), %xmm0, %xmm5
	vaddsd	%xmm5, %xmm12, %xmm12
	addq	$8, %rdi
	subq	$8, %rax
	jmp	.Ls1_loop

	/* ----- horizontal sum -> q[i] ----------------------------------- */
.Lrowq:
	vaddpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm11, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm8, %ymm8
	vextractf128 $1, %ymm8, %xmm1		/* high 128 bits                */
	vaddpd	%xmm1, %xmm8, %xmm8		/* [a0+a2 , a1+a3]              */
	vshufpd	$1, %xmm8, %xmm8, %xmm1		/* [a1+a3 , a0+a2]              */
	vaddsd	%xmm1, %xmm8, %xmm8		/* (a0+a2)+(a1+a3)              */
	vaddsd	%xmm12, %xmm8, %xmm8		/* + scalar tail sum            */
	vmovsd	%xmm8, (%r8)			/* q[i] = ...                   */

	/* next row */
	addq	$8, %r8				/* q++                          */
	addq	$8, %r10			/* r++                          */
	addq	%r11, %rdx			/* A += m doubles (row stride)  */
	decq	%rsi
	jne	.Lrow

.Ldone:
	vzeroupper
	ret

	.size	bicg, .-bicg
	.section .note.GNU-stack,"",@progbits
