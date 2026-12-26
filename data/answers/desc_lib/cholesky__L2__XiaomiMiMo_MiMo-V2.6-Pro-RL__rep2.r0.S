	.file	"cholesky.S"

	.text
	.p2align 4
	.globl	cholesky
	.type	cholesky, @function
cholesky:
	/* System V: rdi = n (long), rsi = A (double *), return value in rax */
	testq	%rdi, %rdi
	jle	.Lret0			/* n <= 0 (defensive): return 0 */

	pushq	%rbp
	pushq	%r13

	leaq	(,%rdi,8), %r9		/* r9  = 8*n        : row stride in bytes */
	imulq	%r9, %rdi		/* rdi = 8*n*n      */
	addq	%rsi, %rdi
	movq	%rdi, %r10		/* r10 = one past the last row */

	movq	%rsi, %r8		/* r8  = &A[j][0] (column loop pointer) */
	xorl	%r13d, %r13d		/* r13 = j */

	.p2align 4
.Lcol:
	movq	%r8, %r11		/* r11 = &A[i][0], first row is i = j */

	.p2align 4
.Lrows:
	prefetcht0 (%r11,%r9)		/* next row */
	prefetcht0 (%r11,%r9,2)

	/*
	 * t = A[i][j] - sum_{k<j} A[i][k]*A[j][k]
	 *
	 * accumulators are shortcut: ymm0 lane0 is seeded with A[i][j]
	 * and all products are *subtracted*, so the final horizontal sum
	 * is exactly t.  (For i = j the second pointer equals the first,
	 * so the squares of the row are subtracted.)                    */
	vpxor	%ymm0, %ymm0, %ymm0
	vmovsd	(%r11,%r13,8), %xmm0	/* acc0 lane 0 = A[i][j] */
	vpxor	%ymm1, %ymm1, %ymm1
	vpxor	%ymm2, %ymm2, %ymm2
	vpxor	%ymm3, %ymm3, %ymm3

	movq	%r8, %rbp		/* p1 -> row j */
	movq	%r11, %rax		/* p2 -> row i */
	movq	%r13, %rcx		/* rcx = j : number of products */
	movq	%r13, %rdx
	andq	$3, %rdx		/* rdx = j & 3 : scalar tail */
	jz	.Ltail_done
.Ltail:
	vmovsd	0(%rbp), %xmm4
	vmovsd	0(%rax), %xmm5
	vmulsd	%xmm5, %xmm4, %xmm5	/* xmm5 = A[i][k]*A[j][k] */
	vsubsd	%xmm5, %xmm0, %xmm0	/* acc0 -= product          */
	addq	$8, %rbp
	addq	$8, %rax
	decq	%rdx
	jnz	.Ltail
.Ltail_done:
	andq	$-4, %rcx		/* remaining count is a multiple of 4 */
	cmpq	$16, %rcx
	jb	.Lv4test

	.p2align 4
.Lv16:
	vmovupd	0(%rbp), %ymm4
	vmovupd	0(%rax), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm5
	vsubpd	%ymm5, %ymm0, %ymm0
	vmovupd	32(%rbp), %ymm4
	vmovupd	32(%rax), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm5
	vsubpd	%ymm5, %ymm1, %ymm1
	vmovupd	64(%rbp), %ymm4
	vmovupd	64(%rax), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm5
	vsubpd	%ymm5, %ymm2, %ymm2
	vmovupd	96(%rbp), %ymm4
	vmovupd	96(%rax), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm5
	vsubpd	%ymm5, %ymm3, %ymm3
	addq	$128, %rbp
	addq	$128, %rax
	subq	$16, %rcx
	cmpq	$16, %rcx
	jae	.Lv16

.Lv4test:
	cmpq	$4, %rcx
	jb	.Lreduce
	.p2align 4
.Lv4:
	vmovupd	0(%rbp), %ymm4
	vmovupd	0(%rax), %ymm5
	vmulpd	%ymm5, %ymm4, %ymm5
	vsubpd	%ymm5, %ymm0, %ymm0
	addq	$32, %rbp
	addq	$32, %rax
	subq	$4, %rcx
	cmpq	$4, %rcx
	jae	.Lv4

.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	/* xmm0 = t */
	/* -------------------------------------------------------------- */

	cmpq	%r8, %r11		/* is this the diagonal entry ? */
	je	.Ldiag

	/* A[i][j] = t / A[j][j]  (with a reciprocal mul) */
	vmulsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%r13,8)
	jmp	.Lnextrow

	.p2align 4
.Ldiag:
	/* A[j][j] - sum_{k<j} A[j][k]^2 must be strictly positive */
	vpxor	%xmm5, %xmm5, %xmm5
	vcomisd	%xmm5, %xmm0
	ja	.Ldiag_ok		/* t > 0 */
	leaq	1(%r13), %rax		/* return j + 1 */
	jmp	.Lepilogue

.Ldiag_ok:
	vsqrtsd	%xmm0, %xmm0, %xmm2	/* d = sqrt(t)           */
	vmovsd	%xmm2, (%r11,%r13,8)	/* A[j][j] = d           */
	vmovsd	.Lone(%rip), %xmm7
	vdivsd	%xmm2, %xmm7, %xmm7	/* xmm7 = 1.0 / d        */

.Lnextrow:
	addq	%r9, %r11
	cmpq	%r10, %r11
	jb	.Lrows

	addq	%r9, %r8		/* next column */
	incq	%r13
	cmpq	%r10, %r8
	jb	.Lcol

	xorl	%eax, %eax		/* success: return 0 */

.Lepilogue:
	popq	%r13
	popq	%rbp
	vzeroupper
	ret

.Lret0:
	xorl	%eax, %eax
	ret

	.size	cholesky, .-cholesky

	.section	.rodata
	.align	8
.Lone:
	.double	1.0

	.section	.note.GNU-stack,"",@progbits
