/*
 * bicg — x86-64, Linux, System V calling convention, GNU as (AT&T syntax)
 *
 *   void bicg(long m, long n, const double *A, double *s, double *q,
 *             const double *p, const double *r);
 *
 * A is an n x m matrix, row-major: element (i,j) is A[i*m + j].
 * s,p have m elements; q,r have n elements.  s and q are output only.
 *
 * Strategy (fused inner loop):
 *   Phase 0 : s[j] = 0.0 for all j = 0..m-1
 *   Phase 1 : for each row i = 0..n-1, walk the row of A once and
 *               - accumulate A[i][j]*p[j]  into dot partials -> q[i]
 *               - s[j] += r[i]*A[i][j]
 *             Vector chunk = 4 columns (256-bit packed doubles), scalar
 *             tail = m & 3 columns.  All accesses are unaligned; no calls,
 *             no AVX-512, no FMA (plain mul + add), default MXCSR.
 *
 * Register map after the prologue:
 *   rbx = 8*m (row length / A row stride, bytes)
 *   r12 = n
 *   r13 = pointer to the current row of A  (A + 8*m*i)
 *   r14 = s base            r15 = p base
 *   r8  = q + 8*i           r9  = r + 8*i
 *   rsi = 8*(m & ~3)        (byte end of the vector part of a row)
 *   rdi = column byte offset d inside the current row
 *   rax = row index i
 */

	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	/* after 5 pushes the 7th argument (r) lives at 48(%rsp) */

	movq	%r9, %r15		/* p */
	movq	48(%rsp), %r9		/* r */
	movq	%rdx, %r13		/* A row pointer */
	movq	%rcx, %r14		/* s */
	movq	%rsi, %r12		/* n */
	leaq	(,%rdi,8), %rbx		/* rbx = 8*m */
	movq	%rbx, %rsi
	andq	$-32, %rsi		/* rsi = 8*(m & ~3) */
	xorl	%eax, %eax		/* i = 0 */
	/* r8 already holds q */

	/*
	 * Phase 0: s[0..m-1] = +0.0
	 */
	vxorpd	%ymm7, %ymm7, %ymm7
	xorl	%edi, %edi		/* d = 0 */
.Lzero_vec:
	cmpq	%rsi, %rdi
	jae	.Lzero_tail
	vmovupd	%ymm7, (%r14,%rdi)	/* 4 zeros */
	addq	$32, %rdi
	jmp	.Lzero_vec

.Lzero_tail:
	cmpq	%rbx, %rdi
	jae	.Lrows
	movq	$0, (%r14,%rdi)		/* +0.0 as 8 bytes */
	addq	$8, %rdi
	jmp	.Lzero_tail

	/*
	 * Phase 1: row loop
	 */
.Lrows:
	cmpq	%r12, %rax
	jge	.Ldone

	vbroadcastsd	(%r9), %ymm0		/* r[i] in all 4 lanes */
	vxorpd	%ymm4, %ymm4, %ymm4		/* vector dot partials */
	vxorpd	%xmm6, %xmm6, %xmm6		/* tail dot accumulator */
	xorl	%edi, %edi			/* d = 0 */

.Lvec:
	cmpq	%rsi, %rdi
	jae	.Lvec_done
	vmovupd	(%r13,%rdi), %ymm1		/* A[i][j..j+3] */
	vmovupd	(%r15,%rdi), %ymm2		/* p[j..j+3] */
	vmulpd	%ymm2, %ymm1, %ymm3		/* A*p */
	vaddpd	%ymm3, %ymm4, %ymm4		/* dot partials */
	vmulpd	%ymm0, %ymm1, %ymm3		/* r[i]*A */
	vaddpd	(%r14,%rdi), %ymm3, %ymm3	/* + s[j..j+3] */
	vmovupd	%ymm3, (%r14,%rdi)
	addq	$32, %rdi
	jmp	.Lvec
.Lvec_done:

.Lsca:
	cmpq	%rbx, %rdi
	jae	.Lreduce
	vmovsd	(%r13,%rdi), %xmm1		/* A[i][j] */
	vmovsd	(%r15,%rdi), %xmm2		/* p[j] */
	vmulsd	%xmm2, %xmm1, %xmm3
	vaddsd	%xmm3, %xmm6, %xmm6		/* dot tail */
	vmulsd	%xmm0, %xmm1, %xmm3		/* r[i]*A[i][j] */
	vaddsd	(%r14,%rdi), %xmm3, %xmm3
	vmovsd	%xmm3, (%r14,%rdi)
	addq	$8, %rdi
	jmp	.Lsca

.Lreduce:
	vextractf128	$1, %ymm4, %xmm2	/* high 4 -> high 2 pair */
	vaddpd	%xmm2, %xmm4, %xmm4		/* 2-lane sum */
	vpermilpd	$1, %xmm4, %xmm2	/* swap the two lanes */
	vaddsd	%xmm2, %xmm4, %xmm4		/* full vector sum */
	vaddsd	%xmm6, %xmm4, %xmm4		/* plus tail columns */
	vmovsd	%xmm4, (%r8)			/* q[i] */

	addq	%rbx, %r13		/* next row of A (+8*m) */
	addq	$8, %r8			/* next q[i] */
	addq	$8, %r9			/* next r[i] */
	incq	%rax
	jmp	.Lrows

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
