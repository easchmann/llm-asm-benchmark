	.text
	.globl	bicg
	.type	bicg, @function

/* void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r)
 *
 * rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p, 8(%rsp) = r
 *
 * Computes s = A^T r (length m) and q = A p (length n).
 * A is n x m, row-major: A[i][j] = A[i*m + j].
 * Only caller-saved registers are used; nothing is saved.
 */
bicg:
	movq	8(%rsp), %r10		/* r10 = r (7th argument) */

	movq	%rdi, %r11
	andq	$-4, %r11		/* r11 = m & -4 (vector trip count) */

	/* ---- 1. Clear s (contents undefined on entry) ---- */
	xorq	%rax, %rax		/* j = 0 */
	vxorpd	%ymm0, %ymm0, %ymm0
.Lclear_vec:
	cmpq	%r11, %rax
	jge	.Lclear_scalar
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lclear_vec
.Lclear_scalar:
	cmpq	%rdi, %rax
	jge	.Lclear_done
	movq	$0, (%rcx,%rax,8)
	addq	$1, %rax
	jmp	.Lclear_scalar
.Lclear_done:

	/* ---- 2. Row loop over i = 0 .. n-1 ---- */
.Lrow_loop:
	testq	%rsi, %rsi
	jle	.Ldone

	vxorpd	%ymm2, %ymm2, %ymm2	/* dot-product accumulator */
	vbroadcastsd (%r10), %ymm3	/* ymm3 = r[i] in all lanes */

	xorq	%rax, %rax		/* j = 0 */

	/* Vector part: 4 columns per iteration */
.Lvec_loop:
	cmpq	%r11, %rax
	jge	.Lreduce
	vmovupd	(%rdx,%rax,8), %ymm4		/* A[i][j..j+3] */
	vmulpd	(%r9,%rax,8), %ymm4, %ymm5	/* A * p */
	vaddpd	%ymm5, %ymm2, %ymm2		/* accumulate dot product */
	vmulpd	%ymm3, %ymm4, %ymm5		/* A * r[i] */
	vaddpd	(%rcx,%rax,8), %ymm5, %ymm5	/* s += A * r[i] */
	vmovupd	%ymm5, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lvec_loop

	/* Reduce ymm2 to a scalar in the low qword of xmm2 */
.Lreduce:
	vextractf128 $1, %ymm2, %xmm0
	vaddpd	%xmm0, %xmm2, %xmm2
	vpermilpd $1, %xmm2, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2

	/* Scalar tail part: remaining columns (m not multiple of 4) */
.Lscalar_loop:
	cmpq	%rdi, %rax
	jge	.Lrow_done
	vmovsd	(%rdx,%rax,8), %xmm4		/* A[i][j] */
	vmulsd	(%r9,%rax,8), %xmm4, %xmm5	/* A * p */
	vaddsd	%xmm5, %xmm2, %xmm2		/* sum += A[i][j] * p[j] */
	vmulsd	%xmm3, %xmm4, %xmm5		/* A * r[i] */
	vaddsd	(%rcx,%rax,8), %xmm5, %xmm5	/* s[j] += A[i][j] * r[i] */
	vmovsd	%xmm5, (%rcx,%rax,8)
	addq	$1, %rax
	jmp	.Lscalar_loop

.Lrow_done:
	vmovsd	%xmm2, (%r8)			/* q[i] = row dot p */

	leaq	(%rdx,%rdi,8), %rdx		/* advance A row pointer by 8*m */
	addq	$8, %r10			/* advance r */
	addq	$8, %r8				/* advance q */
	decq	%rsi
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	ret
	.size	bicg, .-bicg

	.section .note.GNU-stack,"",@progbits
