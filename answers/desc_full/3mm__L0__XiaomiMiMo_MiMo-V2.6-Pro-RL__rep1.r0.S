/* mm3:  E = A*B ;  F = C*D ;  G = E*F
 *
 * A: ni x nk   B: nk x nj   E: ni x nj
 * C: nj x nm   D: nm x nl   F: nj x nl
 * E: ni x nj   F: nj x nl   G: ni x nl
 * All row major.  x86-64, System V, GNU as (AT&T).
 *
 * Strategy: one generic kernel, Z(R x C) = X(R x K) * Y(K x C),
 * blocked 4x4 with 256 bit vectors (AVX/AVX2).  Each output element is
 * accumulated in increasing k order exactly like the reference code
 * (product first, then add), therefore the numerical results are identical.
 */

	.text

/* -------------------------------------------------------------------------
 * Kernel.
 *   Input registers:  r12 = R, r13 = C, r14 = K
 *                     r15 = X (R x K), rbx = Y (K x C), rbp = Z (R x C, out)
 * Internal use of both caller and callee saved registers is fine because
 * this function makes no calls.
 * ------------------------------------------------------------------------- */
	.macro mmkernel

	leaq	(,%r13,8), %r10		/* r10 = 8*C : row stride in bytes of Y and Z */

	/* ---------------- 4 x 4 blocks ---------------- */
	xor	%edi, %edi		/* i0 = 0 */
.L_mi\@:
	leaq	4(%rdi), %rax		/* need rows i0.. i0+3 */
	cmpq	%r12, %rax
	ja	.L_miend\@		/* fewer than 4 rows left */

	xor	%ecx, %ecx		/* j0 = 0 */
.L_mj\@:
	leaq	4(%rcx), %rax		/* need cols j0 .. j0+3 */
	cmpq	%r13, %rax
	ja	.L_mjend\@		/* fewer than 4 cols left */

	/* pointer set up for this block */
	leaq	(,%r14,8), %r11		/* r11 = 8*K : row stride in bytes of X */
	imulq	%r11, %rdi, %rsi
	addq	%r15, %rsi		/* &X[i0+0][0] */
	leaq	(%rsi,%r11,1), %rdx	/* &X[i0+1][0] */
	leaq	(%rdx,%r11,1), %r8	/* &X[i0+2][0] */
	leaq	(%r8,%r11,1), %r9	/* &X[i0+3][0] */
	leaq	(%rbx,%rcx,8), %rax	/* &Y[0][j0] */

	vxorpd	%ymm8, %ymm8, %ymm8
	vxorpd	%ymm9, %ymm9, %ymm9
	vxorpd	%ymm10, %ymm10, %ymm10
	vxorpd	%ymm11, %ymm11, %ymm11

	xor	%r11d, %r11d		/* k = 0 */
.L_mk\@:
	vmovupd	(%rax), %ymm0		/* Y[k][j0 .. j0+3] */
	addq	%r10, %rax		/* next row of Y */

	vbroadcastsd	(%rsi,%r11,8), %ymm1		/* X[i0+0][k] */
	vmulpd	%ymm0, %ymm1, %ymm2
	vaddpd	%ymm8, %ymm2, %ymm8

	vbroadcastsd	(%rdx,%r11,8), %ymm1		/* X[i0+1][k] */
	vmulpd	%ymm0, %ymm1, %ymm2
	vaddpd	%ymm9, %ymm2, %ymm9

	vbroadcastsd	(%r8,%r11,8), %ymm1		/* X[i0+2][k] */
	vmulpd	%ymm0, %ymm1, %ymm2
	vaddpd	%ymm10, %ymm2, %ymm10

	vbroadcastsd	(%r9,%r11,8), %ymm1		/* X[i0+3][k] */
	vmulpd	%ymm0, %ymm1, %ymm2
	vaddpd	%ymm11, %ymm2, %ymm11

	incq	%r11
	cmpq	%r14, %r11
	jb	.L_mk\@

	/* store the 4 x 4 result block */
	imulq	%r10, %rdi, %r11
	leaq	(%rbp,%r11,1), %r11
	leaq	(%r11,%rcx,8), %r11	/* &Z[i0][j0] */
	vmovupd	%ymm8, (%r11)
	addq	%r10, %r11
	vmovupd	%ymm9, (%r11)
	addq	%r10, %r11
	vmovupd	%ymm10, (%r11)
	addq	%r10, %r11
	vmovupd	%ymm11, (%r11)

	addq	$4, %rcx
	jmp	.L_mj\@
.L_mjend\@:
	addq	$4, %rdi
	jmp	.L_mi\@
.L_miend\@:

	/* ---------------- tail rows (row >= R & ~3) ---------------- */
	movq	%r12, %rdi
	andq	$-4, %rdi		/* rdi = R & ~3 */
.L_tr\@:
	cmpq	%r12, %rdi
	jae	.L_trend\@

	leaq	(,%r14,8), %r11
	imulq	%r11, %rdi, %rsi
	addq	%r15, %rsi		/* &X[i][0] */
	imulq	%r10, %rdi, %r8
	addq	%rbp, %r8		/* &Z[i][0] */

	xor	%ecx, %ecx		/* j = 0 */
.L_trj\@:
	cmpq	%r13, %rcx
	jae	.L_trjend\@

	vxorpd	%xmm0, %xmm0, %xmm0
	movq	%rsi, %rdx		/* p = &X[i][0] */
	leaq	(%rbx,%rcx,8), %rax	/* q = &Y[0][j] */
	xor	%r9d, %r9d		/* k = 0 */
.L_trk\@:
	vmovsd	(%rdx), %xmm1
	vmulsd	(%rax), %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm0
	addq	$8, %rdx
	addq	%r10, %rax
	incq	%r9
	cmpq	%r14, %r9
	jb	.L_trk\@

	vmovsd	%xmm0, (%r8,%rcx,8)
	incq	%rcx
	jmp	.L_trj\@
.L_trjend\@:
	incq	%rdi
	jmp	.L_tr\@
.L_trend\@:

	/* ---------------- tail cols (col >= C & ~3) ---------------- */
	movq	%r12, %r11
	andq	$-4, %r11		/* r11 = R & ~3 */
	movq	%r13, %rcx
	andq	$-4, %rcx		/* rcx = C & ~3 */
.L_tc\@:
	cmpq	%r13, %rcx
	jae	.L_tcend\@

	xor	%edi, %edi		/* i = 0 */
.L_tci\@:
	cmpq	%r11, %rdi
	jae	.L_tciend\@

	leaq	(,%r14,8), %rax
	imulq	%rax, %rdi, %rdx
	addq	%r15, %rdx		/* &X[i][0] */
	leaq	(%rbx,%rcx,8), %rax	/* &Y[0][j] */

	vxorpd	%xmm0, %xmm0, %xmm0
	xor	%r9d, %r9d
.L_tck\@:
	vmovsd	(%rdx), %xmm1
	vmulsd	(%rax), %xmm1, %xmm1
	vaddsd	%xmm0, %xmm1, %xmm0
	addq	$8, %rdx
	addq	%r10, %rax
	incq	%r9
	cmpq	%r14, %r9
	jb	.L_tck\@

	imulq	%r10, %rdi, %rax
	addq	%rbp, %rax
	vmovsd	%xmm0, (%rax,%rcx,8)

	incq	%rdi
	jmp	.L_tci\@
.L_tciend\@:
	incq	%rcx
	jmp	.L_tc\@
.L_tcend\@:

	.endm


	.p2align 4
	.globl mm3
	.type mm3, @function
mm3:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$128, %rsp		/* stack slot for the arguments */

	/* incoming: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
	 *           stack: A B F C D G
	 */
	movq	%rdi,   0(%rsp)		/* ni */
	movq	%rsi,   8(%rsp)		/* nj */
	movq	%rdx,  16(%rsp)		/* nk */
	movq	%rcx,  24(%rsp)		/* nl */
	movq	%r8,   32(%rsp)		/* nm */
	movq	%r9,   40(%rsp)		/* E  */
	movq	184(%rsp), %rax
	movq	%rax,  48(%rsp)		/* A  */
	movq	192(%rsp), %rax
	movq	%rax,  56(%rsp)		/* B  */
	movq	200(%rsp), %rax
	movq	%rax,  64(%rsp)		/* F  */
	movq	208(%rsp), %rax
	movq	%rax,  72(%rsp)		/* C  */
	movq	216(%rsp), %rax
	movq	%rax,  80(%rsp)		/* D  */
	movq	224(%rsp), %rax
	movq	%rax,  88(%rsp)		/* G  */

	/* ------------------ E = A * B ------------------ */
	movq	 0(%rsp), %r12		/* R = ni */
	movq	 8(%rsp), %r13		/* C = nj */
	movq	16(%rsp), %r14		/* K = nk */
	movq	48(%rsp), %r15		/* X = A */
	movq	56(%rsp), %rbx		/* Y = B */
	movq	40(%rsp), %rbp		/* Z = E */
	mmkernel

	/* ------------------ F = C * D ------------------ */
	movq	 8(%rsp), %r12		/* R = nj */
	movq	24(%rsp), %r13		/* C = nl */
	movq	32(%rsp), %r14		/* K = nm */
	movq	72(%rsp), %r15		/* X = C */
	movq	80(%rsp), %rbx		/* Y = D */
	movq	64(%rsp), %rbp		/* Z = F */
	mmkernel

	/* ------------------ G = E * F ------------------ */
	movq	 0(%rsp), %r12		/* R = ni */
	movq	24(%rsp), %r13		/* C = nl */
	movq	 8(%rsp), %r14		/* K = nj */
	movq	40(%rsp), %r15		/* X = E */
	movq	64(%rsp), %rbx		/* Y = F */
	movq	88(%rsp), %rbp		/* Z = G */
	mmkernel

	vzeroupper

	addq	$128, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size mm3, .-mm3

	.section .note.GNU-stack,"",@progbits
