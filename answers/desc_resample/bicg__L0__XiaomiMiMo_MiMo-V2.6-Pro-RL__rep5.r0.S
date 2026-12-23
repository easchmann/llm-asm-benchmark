/* bicg.S
 *
 * void bicg(long m, long n, const double *A,
 *           double *s, double *q, const double *p, const double *r);
 *
 * A is n x m, row-major: A[i*m + j].
 * s,p : m elements ; q,r : n elements.
 * x86-64, System V ABI, GNU as (AT&T syntax), AVX / AVX2 / FMA.
 */

	.file	"bicg.S"
	.text
	.globl	bicg
	.type	bicg, @function
	.p2align	4
bicg:
	.cfi_startproc

	/*
	 *  rdi = m
	 *  rsi = n
	 *  rdx = A (row pointer, advances by m elements per row)
	 *  rcx = s (constant base, indexed by j)
	 *  r8  = q (advances by 1 element per row)
	 *  r9  = p (constant base, indexed by j)
	 *  r10 = r (advances by 1 element per row)
	 *  rax = j index, r11 = scratch / counters
	 */
	movq	8(%rsp), %r10		/* r */

	/* ---------------------------------------------------------- */
	/* s[i] = 0.0  for i in [0, m)                                 */
	/* ---------------------------------------------------------- */
	vpxor	%ymm0, %ymm0, %ymm0		/* zero vector */
	movq	%rcx, %r11			/* s cursor */
	movq	%rdi, %rax
	shrq	$2, %rax			/* m / 4 */
	jz	.Lzero_tail
	.p2align	4
.Lzero_vec:
	vmovupd	%ymm0, (%r11)
	addq	$32, %r11
	decq	%rax
	jnz	.Lzero_vec
.Lzero_tail:
	movq	%rdi, %rax
	andq	$3, %rax			/* m % 4 */
	jz	.Lrow_init
.Lzero_scalar:
	vmovsd	%xmm0, (%r11)			/* exact tail, no over-write */
	addq	$8, %r11
	decq	%rax
	jnz	.Lzero_scalar

	/* ---------------------------------------------------------- */
	/* main loop over rows i = 0 .. n-1                            */
	/* ---------------------------------------------------------- */
.Lrow_init:
	testq	%rsi, %rsi
	jz	.Ldone

	.p2align	4
.Lrow:
	vbroadcastsd	(%r10), %ymm2		/* r[i] in every lane */
	vpxor	%ymm0, %ymm0, %ymm0		/* q accumulator 0 (j mod 8 in 0..3) */
	vpxor	%ymm1, %ymm1, %ymm1		/* q accumulator 1 (j mod 8 in 4..7) */
	vxorpd	%xmm4, %xmm4, %xmm4		/* q scalar accumulator */
	xorl	%eax, %eax			/* j = 0 */

	/* ---- groups of 8 elements ---- */
	movq	%rdi, %r11
	shrq	$3, %r11			/* m / 8 */
	jz	.Ltail4
	.p2align	4
.Lloop8:
	vmovupd	(%rdx,%rax,8), %ymm3		/* a0 = A[i][j .. j+3] */
	vmovupd	32(%rdx,%rax,8), %ymm7		/* a1 = A[i][j+4 .. j+7] */
	vfmadd231pd	(%r9,%rax,8), %ymm3, %ymm0	/* acc0 += a0 * p[j..j+3] */
	vfmadd231pd	32(%r9,%rax,8), %ymm7, %ymm1	/* acc1 += a1 * p[j+4..j+7] */
	vmovupd	(%rcx,%rax,8), %ymm5		/* s[j..j+3] */
	vmovupd	32(%rcx,%rax,8), %ymm6		/* s[j+4..j+7] */
	vfmadd231pd	%ymm2, %ymm3, %ymm5		/* s += r[i] * a0 */
	vfmadd231pd	%ymm2, %ymm7, %ymm6		/* s += r[i] * a1 */
	vmovupd	%ymm5, (%rcx,%rax,8)
	vmovupd	%ymm6, 32(%rcx,%rax,8)
	addq	$8, %rax
	decq	%r11
	jnz	.Lloop8

	/* ---- possible group of 4 elements ---- */
.Ltail4:
	testb	$4, %dil			/* bit 2 of m */
	jz	.Ltail1
	vmovupd	(%rdx,%rax,8), %ymm3
	vfmadd231pd	(%r9,%rax,8), %ymm3, %ymm0	/* acc0 += a0 * p[j..j+3] */
	vmovupd	(%rcx,%rax,8), %ymm5
	vfmadd231pd	%ymm2, %ymm3, %ymm5		/* s += r[i] * a0 */
	vmovupd	%ymm5, (%rcx,%rax,8)
	addq	$4, %rax

	/* ---- scalar tail: m % 4 elements ---- */
.Ltail1:
	movq	%rdi, %r11
	andq	$3, %r11
	jz	.Lreduce
.Lloop1:
	vmovsd	(%rdx,%rax,8), %xmm3		/* a = A[i][j] */
	vfmadd231sd	(%r9,%rax,8), %xmm3, %xmm4	/* q_s += a * p[j] */
	vmovsd	(%rcx,%rax,8), %xmm5		/* s[j] */
	vfmadd231sd	%xmm2, %xmm3, %xmm5		/* s[j] += a * r[i] */
	vmovsd	%xmm5, (%rcx,%rax,8)
	addq	$1, %rax
	decq	%r11
	jnz	.Lloop1

	/* ---- reduce and store q[i] ---- */
.Lreduce:
	vextractf128	$1, %ymm0, %xmm3
	vaddpd	%xmm3, %xmm0, %xmm0		/* 2 partials */
	vextractf128	$1, %ymm1, %xmm3
	vaddpd	%xmm3, %xmm1, %xmm1		/* 2 partials */
	vaddpd	%xmm1, %xmm0, %xmm0		/* 2 partials */
	vhaddpd	%xmm0, %xmm0, %xmm0		/* lane0 = sum of vectors */
	vaddsd	%xmm4, %xmm0, %xmm0		/* + scalar tail */
	vmovsd	%xmm0, (%r8)

	/* ---- next row ---- */
	addq	$8, %r8				/* q++ */
	addq	$8, %r10			/* r++ */
	leaq	(%rdx,%rdi,8), %rdx		/* A += m */
	decq	%rsi
	jnz	.Lrow

.Ldone:
	ret
	.cfi_endproc
	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
