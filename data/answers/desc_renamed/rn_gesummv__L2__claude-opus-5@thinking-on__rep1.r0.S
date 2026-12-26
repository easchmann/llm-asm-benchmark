/* call-id: 077028 */
/* void combo_matvec(double *out, const double *Q, double b2, long n,
 *                   double *work, const double *P, double a1,
 *                   const double *xv)
 *
 * rdi = out, rsi = Q, xmm0 = b2, rdx = n,
 * rcx = work, r8 = P, xmm1 = a1, r9 = xv
 *
 * out = a1 * (P*xv) + b2 * (Q*xv)
 *
 * Matrices are column-major, so each matvec is accumulated column by
 * column (unit stride down the columns).
 */

	.text

/* dst[0..n-1] = mat * xv   (column-major gaxpy)
 * clobbers: rax, rbx, r11, ymm4, ymm6, ymm8, ymm9; advances \mat
 * uses: rdx = n, r9 = xv, r10 = n*8
 */
	.macro	MATVEC dst, mat
	/* ---- zero destination ---- */
	vxorpd	%xmm4, %xmm4, %xmm4
	xorq	%rax, %rax
10:	leaq	4(%rax), %r11
	cmpq	%rdx, %r11
	jg	11f
	vmovupd	%ymm4, (\dst,%rax,8)
	movq	%r11, %rax
	jmp	10b
11:	cmpq	%rdx, %rax
	jge	12f
	vmovsd	%xmm4, (\dst,%rax,8)
	incq	%rax
	jmp	11b
12:
	/* ---- loop over columns ---- */
	xorq	%rbx, %rbx
20:	vbroadcastsd (%r9,%rbx,8), %ymm6	/* xv[j] in all lanes */
	xorq	%rax, %rax
	/* 8 doubles per iteration */
21:	leaq	8(%rax), %r11
	cmpq	%rdx, %r11
	jg	22f
	vmovupd	(\mat,%rax,8), %ymm8
	vmovupd	32(\mat,%rax,8), %ymm9
	vmulpd	%ymm6, %ymm8, %ymm8
	vmulpd	%ymm6, %ymm9, %ymm9
	vaddpd	(\dst,%rax,8), %ymm8, %ymm8
	vaddpd	32(\dst,%rax,8), %ymm9, %ymm9
	vmovupd	%ymm8, (\dst,%rax,8)
	vmovupd	%ymm9, 32(\dst,%rax,8)
	movq	%r11, %rax
	jmp	21b
	/* one optional 4-wide block */
22:	leaq	4(%rax), %r11
	cmpq	%rdx, %r11
	jg	23f
	vmovupd	(\mat,%rax,8), %ymm8
	vmulpd	%ymm6, %ymm8, %ymm8
	vaddpd	(\dst,%rax,8), %ymm8, %ymm8
	vmovupd	%ymm8, (\dst,%rax,8)
	movq	%r11, %rax
	/* scalar tail */
23:	cmpq	%rdx, %rax
	jge	24f
	vmovsd	(\mat,%rax,8), %xmm8
	vmulsd	%xmm6, %xmm8, %xmm8
	vaddsd	(\dst,%rax,8), %xmm8, %xmm8
	vmovsd	%xmm8, (\dst,%rax,8)
	incq	%rax
	jmp	23b
24:	addq	%r10, \mat		/* next column */
	incq	%rbx
	cmpq	%rdx, %rbx
	jl	20b
	.endm

	.globl	combo_matvec
	.type	combo_matvec,@function
combo_matvec:
	testq	%rdx, %rdx
	jle	.Lret

	pushq	%rbx

	movq	%rdx, %r10
	shlq	$3, %r10		/* r10 = n * sizeof(double) */

	/* work = P * xv */
	MATVEC	%rcx, %r8

	/* out = Q * xv */
	MATVEC	%rdi, %rsi

	/* out[i] = a1*work[i] + b2*out[i] */
	vbroadcastsd %xmm1, %ymm1	/* a1 */
	vbroadcastsd %xmm0, %ymm0	/* b2 */

	xorq	%rax, %rax
.Lc4:
	leaq	4(%rax), %r11
	cmpq	%rdx, %r11
	jg	.Lc1
	vmovupd	(%rcx,%rax,8), %ymm2
	vmovupd	(%rdi,%rax,8), %ymm3
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm0, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi,%rax,8)
	movq	%r11, %rax
	jmp	.Lc4
.Lc1:
	cmpq	%rdx, %rax
	jge	.Lcdone
	vmovsd	(%rcx,%rax,8), %xmm2
	vmovsd	(%rdi,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm2, %xmm2
	vmulsd	%xmm0, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi,%rax,8)
	incq	%rax
	jmp	.Lc1
.Lcdone:
	popq	%rbx
	vzeroupper
.Lret:
	ret
	.size	combo_matvec, .-combo_matvec
	.section	.note.GNU-stack,"",@progbits
