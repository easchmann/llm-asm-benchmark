	.file	"bicg.S"
	.text
	.globl	bicg
	.type	bicg, @function

/*
 * void bicg(long m, long n, const double *A, double *s, double *q,
 *           const double *p, const double *r);
 *
 * A is n x m, row-major: A[i][j] == A[i*m + j]
 *
 * System V arguments:  rdi = m, rsi = n, rdx = A, rcx = s, r8 = q,
 *                      r9 = p, 8(%rsp) = r
 */
bicg:
	movq	8(%rsp), %r10		/* r10 = r                    */
	movq	%rdi, %r11
	andq	$-4, %r11		/* r11 = m & -4 (vec. limit)  */

	/* ---------- s[j] = 0 for j = 0 .. m-1 ---------- */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Lzero_vec:
	cmpq	%r11, %rax
	jge	.Lzero_scalar
	vmovupd	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_vec
.Lzero_scalar:
	cmpq	%rdi, %rax
	jge	.Lrows
	movq	$0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lzero_scalar

	/* ---------- loop over rows ---------- */
.Lrows:
	testq	%rsi, %rsi
	jle	.Ldone
.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2	/* ymm2 = row dot accumulator */
	vbroadcastsd	(%r10), %ymm3	/* ymm3 = r[i] (4x)           */
	xorl	%eax, %eax		/* j = 0                      */
	testq	%r11, %r11
	jle	.Ltail

	/* vector part: j = 0,4,...,r11-4 */
.Lvec:
	vmovupd	(%rdx,%rax,8), %ymm0	/* A[i][j..j+3]              */
	vmovupd	(%r9,%rax,8), %ymm1	/* p[j..j+3]                 */
	vmulpd	%ymm0, %ymm1, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2	/* q partial sum             */
	vmulpd	%ymm0, %ymm3, %ymm5	/* A[i][j..j+3] * r[i]       */
	vaddpd	(%rcx,%rax,8), %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx,%rax,8)	/* s[j..j+3]                */
	addq	$4, %rax
	cmpq	%r11, %rax
	jl	.Lvec

	/* reduce ymm2 to a scalar in xmm2 */
	vextractf128	$1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2

	/* scalar tail: j = r11 .. m-1 */
.Ltail:
	cmpq	%rdi, %rax
	jge	.Lstore_q
	vmovsd	(%rdx,%rax,8), %xmm0	/* a = A[i][j]               */
	vmulsd	(%r9,%rax,8), %xmm0, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2	/* q partial sum            */
	vmulsd	%xmm3, %xmm0, %xmm4	/* a * r[i]                 */
	vaddsd	(%rcx,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)	/* s[j]                     */
	incq	%rax
	jmp	.Ltail

.Lstore_q:
	vmovsd	%xmm2, (%r8)		/* q[i] = row dot p          */
	addq	$8, %r8			/* q++                       */
	addq	$8, %r10		/* r++                       */
	leaq	(%rdx,%rdi,8), %rdx	/* A -> next row (+8*m)      */
	decq	%rsi			/* rows remaining            */
	jnz	.Lrow

.Ldone:
	vzeroupper
	ret

	.size	bicg, .-bicg

	.section	.note.GNU-stack,"",@progbits
