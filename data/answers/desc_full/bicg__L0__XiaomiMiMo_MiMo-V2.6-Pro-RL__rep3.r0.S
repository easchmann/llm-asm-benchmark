	.file	"bicg.S"

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	/*
	 * void bicg(long m, long n, const double *A,
	 *           double *s, double *q,
	 *           const double *p, const double *r)
	 *
	 * System V AMD64 arguments:
	 *   rdi = m (>= 1)
	 *   rsi = n (>= 1)
	 *   rdx = A  -- n x m matrix, row-major
	 *   rcx = s  -- m elements (output)
	 *   r8  = q  -- n elements (output)
	 *   r9  = p  -- m elements (input)
	 *   8(%rsp) = r -- n elements (input)   (7th argument)
	 *
	 * Register roles inside the function:
	 *   r12 = m, r13 = n
	 *   rbx = s (base), rbp = p (base)
	 *   r14 = current row of A, r15 = current r[i], r10 = current q[i]
	 */

	movq	8(%rsp), %r11		/* r: loaded before we push anything */

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* m */
	movq	%rsi, %r13		/* n */
	movq	%rdx, %r14		/* A: row cursor */
	movq	%rcx, %rbx		/* s: base */
	movq	%r8, %r10		/* q: cursor */
	movq	%r9, %rbp		/* p: base */
	movq	%r11, %r15		/* r: cursor */

	/* ---------------------------------------------------------------- */
	/* s[j] = 0.0   for j = 0 .. m-1                                     */
	/* ---------------------------------------------------------------- */
	vpxor	%ymm0, %ymm0, %ymm0
	leaq	(,%r12,8), %r8		/* length of s in bytes */
	xorl	%ecx, %ecx
	movq	%r8, %rax
	andq	$-32, %rax		/* end of 32 byte stores */
	jmp	.Lz32t
.Lz32:
	vmovupd	%ymm0, (%rbx,%rcx)
	addq	$32, %rcx
.Lz32t:
	cmpq	%rax, %rcx
	jb	.Lz32

	movq	%r8, %rdx
	subq	%rcx, %rdx		/* bytes left (0 .. 24) */
	cmpq	$16, %rdx
	jb	.Lz8t
	vmovupd	%xmm0, (%rbx,%rcx)	/* 2 remaining doubles */
	addq	$16, %rcx
.Lz8t:
	cmpq	%r8, %rcx
	jae	.Lzdone
.Lz8:
	vmovsd	%xmm0, (%rbx,%rcx)	/* 1 remaining double */
	addq	$8, %rcx
	cmpq	%r8, %rcx
	jb	.Lz8
.Lzdone:

	/* ---------------------------------------------------------------- */
	/* main loop over the rows i = 0 .. n-1                              */
	/* ---------------------------------------------------------------- */
	movq	%r13, %rdi		/* rows left (n >= 1: do-while) */

.Lrow:
	vmovsd	(%r15), %xmm0		/* r[i] */
	vbroadcastsd	%xmm0, %ymm0	/* r[i] in four lanes */

	vpxor	%ymm15, %ymm15, %ymm15	/* accumulator for q[i] */
	vpxor	%ymm14, %ymm14, %ymm14	/* second accumulator for q[i] */

	xorl	%ecx, %ecx		/* byte offset inside row i */
	leaq	(,%r12,8), %rax		/* length of row in bytes */
	movq	%r12, %rsi
	andq	$3, %rsi		/* k = m & 3: leading scalar columns */

	jmp	.LscT
.Lsc:
	vmovsd	(%r14,%rcx), %xmm1	/* A[i,j] */
	vmovsd	(%rbp,%rcx), %xmm2	/* p[j] */
	vmulsd	%xmm2, %xmm1, %xmm3	/* A[i,j]*p[j] */
	vaddsd	%xmm3, %xmm15, %xmm15
	vmulsd	%xmm0, %xmm1, %xmm4	/* r[i]*A[i,j] */
	vaddsd	(%rbx,%rcx), %xmm4, %xmm5
	vmovsd	%xmm5, (%rbx,%rcx)	/* s[j] updated */
	addq	$8, %rcx
.LscT:
	testq	%rsi, %rsi
	je	.Lav
	decq	%rsi
	jmp	.Lsc

	/* main body: 8 columns per iteration
	   (m - k is a multiple of 4, so at most one 4-column chunk remains) */
.Lav:
	movq	%rax, %rdx
	subq	$64, %rdx		/* last offset at which 8 columns fit */
	jmp	.LavT
.Lav8:
	vmovupd	(%r14,%rcx), %ymm1	/* A[i, j .. j+3] */
	vmovupd	(%rbp,%rcx), %ymm2	/* p[   j .. j+3] */
	vmulpd	%ymm2, %ymm1, %ymm3
	vaddpd	%ymm3, %ymm15, %ymm15
	vmulpd	%ymm0, %ymm1, %ymm4	/* r[i]*A */
	vaddpd	(%rbx,%rcx), %ymm4, %ymm5
	vmovupd	%ymm5, (%rbx,%rcx)	/* s[column] updated */

	vmovupd	32(%r14,%rcx), %ymm1	/* A[i, j+4 .. j+7] */
	vmovupd	32(%rbp,%rcx), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm3
	vaddpd	%ymm3, %ymm14, %ymm14
	vmulpd	%ymm0, %ymm1, %ymm4
	vaddpd	32(%rbx,%rcx), %ymm4, %ymm5
	vmovupd	%ymm5, 32(%rbx,%rcx)

	addq	$64, %rcx
.LavT:
	cmpq	%rdx, %rcx
	jle	.Lav8

	/* maybe 4 columns still to process */
	cmpq	%rax, %rcx
	jae	.Lred
	vmovupd	(%r14,%rcx), %ymm1
	vmovupd	(%rbp,%rcx), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm3
	vaddpd	%ymm3, %ymm15, %ymm15
	vmulpd	%ymm0, %ymm1, %ymm4
	vaddpd	(%rbx,%rcx), %ymm4, %ymm5
	vmovupd	%ymm5, (%rbx,%rcx)

	/* horizontal reduction of the 8 partial sums -> q[i] */
.Lred:
	vaddpd	%ymm14, %ymm15, %ymm15
	vextractf128	$1, %ymm15, %xmm1
	vaddpd	%xmm1, %xmm15, %xmm2
	vpermilpd	$1, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm4
	vmovsd	%xmm4, (%r10)		/* q[i] = sum */

	leaq	(%r14,%r12,8), %r14	/* next row of A */
	addq	$8, %r15		/* next r[i] */
	addq	$8, %r10		/* next q[i] */
	decq	%rdi
	jnz	.Lrow

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	bicg, .-bicg
	.section	.note.GNU-stack,"",@progbits
