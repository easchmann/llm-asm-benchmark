/*
 * bicg(long m, long n, const double *A, double *s, double *q,
 *      const double *p, const double *r)
 *
 *   A is n x m, row-major:  A[i][j] = A[i*m + j]
 *   s,p : m elements ;  q,r : n elements
 *
 *   s[j] = sum_i r[i] * A[i][j]
 *   q[i] = sum_j A[i][j] * p[j]
 *
 * x86-64, System V ABI, GNU assembler (AT&T syntax).
 * Uses AVX 256-bit packed doubles (all loads/stores are unaligned).
 * No external calls, no callee-saved registers, %rsp is untouched.
 */

	.text
	.p2align 4
	.globl	bicg
	.type	bicg, @function

bicg:
	/* --------------------------------------------------------------
	 * Arguments:
	 *   %rdi = m   %rsi = n   %rdx = A
	 *   %rcx = s   %r8  = q   %r9  = p
	 *   8(%rsp) = r   (7th argument; %rsp is never modified)
	 * -------------------------------------------------------------- */
	movq	8(%rsp), %r10			/* r (running pointer) */

	/* --------------------------------------------------------------
	 * Stage A: s[0..m-1] = +0.0   (done before any read of s)
	 * -------------------------------------------------------------- */
	vxorpd	%ymm11, %ymm11, %ymm11		/* +0.0, four lanes */
	movq	%rdi, %rax
	andq	$-4, %rax			/* bound = m & ~3 */
	xorq	%r11, %r11
	cmpq	%rax, %r11
	jge	.Lzero_tail

	.p2align 4
.Lzero_vec:					/* 4 elements per store */
	vmovupd	%ymm11, (%rcx,%r11,8)
	addq	$4, %r11
	cmpq	%rax, %r11
	jl	.Lzero_vec

.Lzero_tail:					/* remaining m & 3 elements */
	cmpq	%rdi, %r11
	jge	.Lrows

	.p2align 4
.Lzero_scal:
	vmovsd	%xmm11, (%rcx,%r11,8)
	incq	%r11
	cmpq	%rdi, %r11
	jl	.Lzero_scal

	/* --------------------------------------------------------------
	 * Stage B: loop over the n rows of A
	 * -------------------------------------------------------------- */
.Lrows:
	testq	%rsi, %rsi
	jz	.Lend

	.p2align 4
.Lrow:
	vbroadcastsd	(%r10), %ymm0		/* R = r[i] x 4 lanes */
	vmovsd	(%r10), %xmm13			/* r[i], scalar copy */
	vxorpd	%ymm9, %ymm9, %ymm9		/* q acc  (j .. j+3) */
	vxorpd	%ymm10, %ymm10, %ymm10		/* q acc  (j+4 .. j+7) */
	vxorpd	%xmm12, %xmm12, %xmm12		/* q acc  (scalar tail) */

	/* ---- V2 loop: 8 columns (64 bytes) per iteration ---- */
	movq	%rdi, %rax
	andq	$-8, %rax			/* bound = m & ~7 */
	xorq	%r11, %r11
	cmpq	%rax, %r11
	jge	.Lv1

	.p2align 4
.Lv2:
	vmovupd	(%rdx,%r11,8), %ymm1		/* A0 = A[i][j .. j+3] */
	vmovupd	32(%rdx,%r11,8), %ymm2		/* A1 = A[i][j+4 .. j+7] */
	vmovupd	(%r9,%r11,8), %ymm5		/* P0 = p[j .. j+3] */
	vmovupd	32(%r9,%r11,8), %ymm6		/* P1 = p[j+4 .. j+7] */
	vmovupd	(%rcx,%r11,8), %ymm3		/* S0 = s[j .. j+3] */
	vmovupd	32(%rcx,%r11,8), %ymm4		/* S1 = s[j+4 .. j+7] */
	vmulpd	%ymm1, %ymm0, %ymm7		/* r[i]*A0 */
	vmulpd	%ymm2, %ymm0, %ymm8		/* r[i]*A1 */
	vaddpd	%ymm7, %ymm3, %ymm3		/* s += r[i]*A */
	vaddpd	%ymm8, %ymm4, %ymm4
	vmovupd	%ymm3, (%rcx,%r11,8)		/* store s */
	vmovupd	%ymm4, 32(%rcx,%r11,8)
	vmulpd	%ymm5, %ymm1, %ymm7		/* A0*P0 */
	vmulpd	%ymm6, %ymm2, %ymm8		/* A1*P1 */
	vaddpd	%ymm7, %ymm9, %ymm9		/* q acc */
	vaddpd	%ymm8, %ymm10, %ymm10
	addq	$8, %r11
	cmpq	%rax, %r11
	jl	.Lv2

	/* ---- V1 loop: 4 columns, at most one iteration ---- */
.Lv1:
	movq	%rdi, %rax
	andq	$-4, %rax			/* bound = m & ~3 */
	cmpq	%rax, %r11
	jge	.Lstail

	vmovupd	(%rdx,%r11,8), %ymm1		/* A0 */
	vmovupd	(%r9,%r11,8), %ymm2		/* P0 */
	vmovupd	(%rcx,%r11,8), %ymm3		/* S0 */
	vmulpd	%ymm1, %ymm0, %ymm4		/* r[i]*A0 */
	vaddpd	%ymm4, %ymm3, %ymm3		/* s += ... */
	vmovupd	%ymm3, (%rcx,%r11,8)
	vmulpd	%ymm2, %ymm1, %ymm4		/* A0*P0 */
	vaddpd	%ymm4, %ymm9, %ymm9
	addq	$4, %r11

	/* ---- scalar tail: remaining m & 3 columns ---- */
.Lstail:
	cmpq	%rdi, %r11
	jge	.Lreduce

	.p2align 4
.Lstail_loop:
	vmovsd	(%rdx,%r11,8), %xmm1		/* a = A[i][j] */
	vmovsd	(%r9,%r11,8), %xmm2		/* p[j] */
	vmovsd	(%rcx,%r11,8), %xmm3		/* s[j] */
	vmulpd	%xmm13, %xmm1, %xmm4		/* r[i]*a  (vmulsd semantics) */
	vaddsd	%xmm4, %xmm3, %xmm3		/* s[j] + r[i]*a */
	vmovsd	%xmm3, (%rcx,%r11,8)		/* store s[j] */
	vmulpd	%xmm2, %xmm1, %xmm4		/* a*p[j] */
	vaddsd	%xmm4, %xmm12, %xmm12		/* q acc += a*p[j] */
	incq	%r11
	cmpq	%rdi, %r11
	jl	.Lstail_loop

	/* ---- reduce the q accumulator of this row and store q[i] ---- */
.Lreduce:
	vaddpd	%ymm10, %ymm9, %ymm9		/* 4 + 4 lanes */
	vextractf128	$1, %ymm9, %xmm7	/* high 128 bits */
	vaddpd	%xmm7, %xmm9, %xmm7		/* 2 lanes */
	vshufpd	$1, %xmm7, %xmm7, %xmm8		/* swap lanes */
	vaddsd	%xmm8, %xmm7, %xmm7		/* 1 lane */
	vaddsd	%xmm12, %xmm7, %xmm7		/* + scalar tail sum */
	vmovsd	%xmm7, (%r8)			/* q[i] */

	/* ---- next row ---- */
	leaq	(%rdx,%rdi,8), %rdx		/* A_row += m (doubles) */
	addq	$8, %r8				/* q++ */
	addq	$8, %r10			/* r++ */
	decq	%rsi
	jnz	.Lrow

.Lend:
	vzeroupper
	ret

	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
