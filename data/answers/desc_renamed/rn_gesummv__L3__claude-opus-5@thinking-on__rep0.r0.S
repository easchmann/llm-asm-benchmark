	.text
	.globl	combo_matvec
	.type	combo_matvec, @function

/* ------------------------------------------------------------------
 * MATVEC dst, mat :  dst[0..n-1] = mat * xv   (mat is n x n, col-major)
 *   clobbers: rax, r11, \mat (used as walking column pointer),
 *             ymm0, ymm1, ymm2
 *   uses:     rdx = n, rbx = n-4, r9 = xv, r10 = n*8 (column stride)
 * ------------------------------------------------------------------ */
.macro MATVEC dst, mat
	/* dst[] = 0 */
	vxorpd	%xmm0, %xmm0, %xmm0
	xorl	%eax, %eax
1:	cmpq	%rbx, %rax		/* while i <= n-4  (signed) */
	jg	2f
	vmovupd	%ymm0, (\dst,%rax,8)
	addq	$4, %rax
	jmp	1b
2:	cmpq	%rdx, %rax
	jge	3f
	vmovsd	%xmm0, (\dst,%rax,8)
	addq	$1, %rax
	jmp	2b

	/* for j = 0 .. n-1 : dst[] += mat[:,j] * xv[j] */
3:	xorl	%r11d, %r11d
4:	vbroadcastsd	(%r9,%r11,8), %ymm1	/* xv[j] in all lanes */
	xorl	%eax, %eax
5:	cmpq	%rbx, %rax
	jg	6f
	vmovupd	(\mat,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(\dst,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (\dst,%rax,8)
	addq	$4, %rax
	jmp	5b
6:	cmpq	%rdx, %rax
	jge	7f
	vmovsd	(\mat,%rax,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(\dst,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (\dst,%rax,8)
	addq	$1, %rax
	jmp	6b
7:	addq	%r10, \mat		/* next column */
	addq	$1, %r11
	cmpq	%rdx, %r11
	jl	4b
.endm

/* void combo_matvec(double *out, const double *Q, double b2, long n,
 *                   double *work, const double *P, double a1,
 *                   const double *xv)
 *   rdi=out  rsi=Q  xmm0=b2  rdx=n  rcx=work  r8=P  xmm1=a1  r9=xv
 */
combo_matvec:
	testq	%rdx, %rdx
	jle	.Lret

	pushq	%rbx

	/* keep the scalars broadcast in high ymm regs */
	vbroadcastsd	%xmm1, %ymm14		/* a1 */
	vbroadcastsd	%xmm0, %ymm15		/* b2 */

	movq	%rdx, %r10
	shlq	$3, %r10			/* column stride in bytes */
	leaq	-4(%rdx), %rbx			/* n-4 (may be negative) */

	MATVEC	%rcx, %r8			/* work = P * xv */
	MATVEC	%rdi, %rsi			/* out  = Q * xv */

	/* out[i] = a1*work[i] + b2*out[i] */
	xorl	%eax, %eax
.Lc4:
	cmpq	%rbx, %rax
	jg	.Lc1
	vmovupd	(%rcx,%rax,8), %ymm2
	vmulpd	%ymm14, %ymm2, %ymm2
	vmovupd	(%rdi,%rax,8), %ymm3
	vmulpd	%ymm15, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%rdi,%rax,8)
	addq	$4, %rax
	jmp	.Lc4
.Lc1:
	cmpq	%rdx, %rax
	jge	.Ldone
	vmovsd	(%rcx,%rax,8), %xmm2
	vmulsd	%xmm14, %xmm2, %xmm2
	vmovsd	(%rdi,%rax,8), %xmm3
	vmulsd	%xmm15, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi,%rax,8)
	addq	$1, %rax
	jmp	.Lc1

.Ldone:
	popq	%rbx
	vzeroupper
.Lret:
	ret

	.size	combo_matvec, .-combo_matvec
	.section	.note.GNU-stack,"",@progbits
