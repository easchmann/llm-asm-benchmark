/*
 *  cg() -- unpreconditioned conjugate gradient for the 3-D seven point
 *          Laplacian  (A u)_(i,j,k) = 6u - u_(i-1..) - u_(i+1..) -
 *          u_(..j-1..) - u_(..j+1..) - u_(..k-1) - u_(..k+1),
 *          neighbours outside the grid counting as zero.
 *
 *   double cg(long nx, long ny, long nz, long iters,
 *             const double *b, double *x, double *work);
 *
 *  GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
 *  Only SSE2 / AVX style encodings are used; no external calls.
 *
 *  layout of work (3*nx*ny*nz doubles):
 *      r   = work + 0*n
 *      p   = work + 1*n
 *      Ap  = work + 2*n
 */

/* ------------------------------------------------------------------ */
/* DOT2 A,B : %xmm0 = sum_i A[i]*B[i]   (n = #elements in %rbx)       */
/*            A and B are pointer registers, left untouched.          */
/*            clobbers: %rax,%rdi,%rsi,ymm0-3                         */
/* ------------------------------------------------------------------ */
	.macro	DOT2 A, B
	vpxor		%ymm0, %ymm0, %ymm0		/* acc0 */
	vpxor		%ymm1, %ymm1, %ymm1		/* acc1 */
	movq		\A, %rdi
	movq		\B, %rsi
	movq		%rbx, %rax
	cmpq		$8, %rax
	jb		.Ld2_4\@
.Ld2_8\@:
	vmovupd		(%rdi), %ymm2
	vmovupd		(%rsi), %ymm3
	vmulpd		%ymm3, %ymm2, %ymm2
	vaddpd		%ymm2, %ymm0, %ymm0
	vmovupd		32(%rdi), %ymm2
	vmovupd		32(%rsi), %ymm3
	vmulpd		%ymm3, %ymm2, %ymm2
	vaddpd		%ymm2, %ymm1, %ymm1
	addq		$64, %rdi
	addq		$64, %rsi
	subq		$8, %rax
	cmpq		$8, %rax
	jae		.Ld2_8\@
.Ld2_4\@:
	cmpq		$4, %rax
	jb		.Ld2_s\@
	vmovupd		(%rdi), %ymm2
	vmovupd		(%rsi), %ymm3
	vmulpd		%ymm3, %ymm2, %ymm2
	vaddpd		%ymm2, %ymm0, %ymm0
	addq		$32, %rdi
	addq		$32, %rsi
	subq		$4, %rax
.Ld2_s\@:
	vpxor		%xmm3, %xmm3, %xmm3		/* scalar tail acc */
	testq		%rax, %rax
	jz		.Ld2_h\@
.Ld2_sl\@:
	vmovsd		(%rdi), %xmm2
	vmulsd		(%rsi), %xmm2, %xmm2
	vaddsd		%xmm2, %xmm3, %xmm3
	addq		$8, %rdi
	addq		$8, %rsi
	decq		%rax
	jnz		.Ld2_sl\@
.Ld2_h\@:
	vaddpd		%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd		%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd		%xmm1, %xmm0, %xmm0
	vaddsd		%xmm3, %xmm0, %xmm0
	.endm

/* ------------------------------------------------------------------ */
/* AXPY2 D,S : D[i] += %xmm15 * S[i]   (n = #elements in %rbx)        */
/* ------------------------------------------------------------------ */
	.macro	AXPY2 D, S
	vunpcklpd	%xmm15, %xmm15, %xmm0
	vinsertf128	$1, %xmm0, %ymm0, %ymm0		/* coeff x 4 */
	movq		\D, %rdi
	movq		\S, %rsi
	movq		%rbx, %rax
	cmpq		$4, %rax
	jb		.La2_s\@
.La2_v\@:
	vmovupd		(%rdi), %ymm1
	vmovupd		(%rsi), %ymm2
	vmulpd		%ymm0, %ymm2, %ymm2
	vaddpd		%ymm2, %ymm1, %ymm1
	vmovupd		%ymm1, (%rdi)
	addq		$32, %rdi
	addq		$32, %rsi
	subq		$4, %rax
	cmpq		$4, %rax
	jae		.La2_v\@
.La2_s\@:
	testq		%rax, %rax
	jz		.La2_d\@
.La2_sl\@:
	vmovsd		(%rdi), %xmm1
	vmovsd		(%rsi), %xmm2
	vmulsd		%xmm15, %xmm2, %xmm2
	vaddsd		%xmm2, %xmm1, %xmm1
	vmovsd		%xmm1, (%rdi)
	addq		$8, %rdi
	addq		$8, %rsi
	decq		%rax
	jnz		.La2_sl\@
.La2_d\@:
	.endm

/* ------------------------------------------------------------------ */
/* XPBY2 D,S : D[i] = D[i]*%xmm15 + S[i]   (n = #elements in %rbx)    */
/* ------------------------------------------------------------------ */
	.macro	XPBY2 D, S
	vunpcklpd	%xmm15, %xmm15, %xmm0
	vinsertf128	$1, %xmm0, %ymm0, %ymm0		/* coeff x 4 */
	movq		\D, %rdi
	movq		\S, %rsi
	movq		%rbx, %rax
	cmpq		$4, %rax
	jb		.Lb2_s\@
.Lb2_v\@:
	vmovupd		(%rdi), %ymm1
	vmovupd		(%rsi), %ymm2
	vmulpd		%ymm0, %ymm1, %ymm1
	vaddpd		%ymm2, %ymm1, %ymm1
	vmovupd		%ymm1, (%rdi)
	addq		$32, %rdi
	addq		$32, %rsi
	subq		$4, %rax
	cmpq		$4, %rax
	jae		.Lb2_v\@
.Lb2_s\@:
	testq		%rax, %rax
	jz		.Lb2_d\@
.Lb2_sl\@:
	vmovsd		(%rdi), %xmm1
	vmovsd		(%rsi), %xmm2
	vmulsd		%xmm15, %xmm1, %xmm1
	vaddsd		%xmm2, %xmm1, %xmm1
	vmovsd		%xmm1, (%rdi)
	addq		$8, %rdi
	addq		$8, %rsi
	decq		%rax
	jnz		.Lb2_sl\@
.Lb2_d\@:
	.endm

/* ------------------------------------------------------------------ */
/* APPLY_A : v = A u     (7 point Laplacian, zero boundary)           */
/*   in  : %r8 = u, %r9 = v      (nx*ny*nz doubles each)              */
/*   %r12 = nx, %r13 = ny, %r14 = nz must be set.                      */
/*   clobbers: %rax,%rcx,%rdx,%rsi,%rdi,%r10,%r11, vector regs        */
/* ------------------------------------------------------------------ */
	.macro	APPLY_A
	/* strides: %r10 = 8*nz (j-row), %r11 = 8*ny*nz (i-row) */
	movq	%r14, %r10
	shlq	$3, %r10
	movq	%r13, %r11
	imulq	%r14, %r11
	shlq	$3, %r11
	vmovups	.Lsix(%rip), %ymm7			/* 6.0 x 4 */
	xorl	%edx, %edx				/* i = 0 */
.Lap_i\@:
	xorl	%ecx, %ecx				/* j = 0 */
.Lap_j\@:
	/* ---- lateral neighbours (i+-1, j+-1) ---- */
	vpxor	%xmm12, %xmm12, %xmm12			/* lat = 0 */
	testl	%edx, %edx
	je	.Lap_a\@
	movq	%r8, %rdi
	subq	%r11, %rdi
	vaddsd	(%rdi), %xmm12, %xmm12
.Lap_a\@:
	leaq	1(%rdx), %rax
	cmpq	%r12, %rax
	jge	.Lap_b\@
	leaq	(%r8,%r11), %rdi
	vaddsd	(%rdi), %xmm12, %xmm12
.Lap_b\@:
	testl	%ecx, %ecx
	je	.Lap_c\@
	movq	%r8, %rdi
	subq	%r10, %rdi
	vaddsd	(%rdi), %xmm12, %xmm12
.Lap_c\@:
	leaq	1(%rcx), %rax
	cmpq	%r13, %rax
	jge	.Lap_d\@
	leaq	(%r8,%r10), %rdi
	vaddsd	(%rdi), %xmm12, %xmm12
.Lap_d\@:
	vunpcklpd	%xmm12, %xmm12, %xmm6
	vinsertf128	$1, %xmm6, %ymm6, %ymm6		/* lat x 4 */

	/* ---- k direction ---- */
	cmpq	$1, %r14
	je	.Lap_k1\@

	/* k = 0 :  v[0] = 6*u[0] - lat - u[1] */
	vmovsd		(%r8), %xmm0
	vmulsd		.Lsix(%rip), %xmm0, %xmm0
	vsubsd		8(%r8), %xmm0, %xmm0
	vsubsd		%xmm12, %xmm0, %xmm0
	vmovsd		%xmm0, (%r9)

	/* interior k = 1 .. nz-2 */
	movq		%r14, %rax
	subq		$2, %rax
	jle		.Lap_tail\@
	leaq		8(%r8), %rdi
	leaq		8(%r9), %rsi
	cmpq		$4, %rax
	jb		.Lap_scal\@
.Lap_vec\@:
	vmovupd		-8(%rdi), %ymm0			/* u[k-1 .. k+2] */
	vmovupd		(%rdi), %ymm1			/* u[k   .. k+3] */
	vmovupd		8(%rdi), %ymm2			/* u[k+1 .. k+4] */
	vaddpd		%ymm2, %ymm0, %ymm0
	vmulpd		%ymm7, %ymm1, %ymm3
	vsubpd		%ymm0, %ymm3, %ymm3
	vsubpd		%ymm6, %ymm3, %ymm3
	vmovupd		%ymm3, (%rsi)
	addq		$32, %rdi
	addq		$32, %rsi
	subq		$4, %rax
	cmpq		$4, %rax
	jae		.Lap_vec\@
.Lap_scal\@:
	testq		%rax, %rax
	jz		.Lap_tail\@
.Lap_sl\@:
	vmovsd		(%rdi), %xmm0
	vmulsd		.Lsix(%rip), %xmm0, %xmm0
	vsubsd		-8(%rdi), %xmm0, %xmm0
	vsubsd		8(%rdi), %xmm0, %xmm0
	vsubsd		%xmm12, %xmm0, %xmm0
	vmovsd		%xmm0, (%rsi)
	addq		$8, %rdi
	addq		$8, %rsi
	decq		%rax
	jnz		.Lap_sl\@

.Lap_tail\@:
	/* k = nz-1 :  v[nz-1] = 6*u[nz-1] - lat - u[nz-2] */
	leaq		-8(%r8,%r10), %rdi
	vmovsd		(%rdi), %xmm0
	vmulsd		.Lsix(%rip), %xmm0, %xmm0
	vsubsd		-8(%rdi), %xmm0, %xmm0
	vsubsd		%xmm12, %xmm0, %xmm0
	vmovsd		%xmm0, -8(%r9,%r10)
	jmp		.Lap_next\@

.Lap_k1\@:
	/* nz == 1 :  v[0] = 6*u[0] - lat */
	vmovsd		(%r8), %xmm0
	vmulsd		.Lsix(%rip), %xmm0, %xmm0
	vsubsd		%xmm12, %xmm0, %xmm0
	vmovsd		%xmm0, (%r9)

.Lap_next\@:
	addq	%r10, %r8
	addq	%r10, %r9
	incq	%rcx
	cmpq	%r13, %rcx
	jl	.Lap_j\@
	incq	%rdx
	cmpq	%r12, %rdx
	jl	.Lap_i\@
	.endm

/* ------------------------------------------------------------------ */

	.text
	.globl	cg
	.type	cg, @function
cg:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$56, %rsp			/* rsp is 16 byte aligned here */

	/* ---- arguments ---- */
	movq	%rdi, %r12			/* nx */
	movq	%rsi, %r13			/* ny */
	movq	%rdx, %r14			/* nz */
	movq	%rcx, %r15			/* iters */
	movq	%r9,  0(%rsp)			/* x   */
	movq	%r8,  8(%rsp)			/* b   */
	movq	112(%rsp), %rbp			/* work */

	/* n = nx*ny*nz */
	movq	%r12, %rax
	imulq	%r13, %rax
	imulq	%r14, %rax
	movq	%rax, %rbx			/* n */

	/* ---- Ap = A x ---- */
	leaq	(,%rbx,8), %rax			/* 8n */
	movq	0(%rsp), %r8			/* u = x */
	leaq	(%rbp,%rax,2), %r9		/* Ap = work + 16n */
	APPLY_A

	/* ---- r = b - Ap ; p = r ---- */
	movq	8(%rsp), %r8			/* b  */
	leaq	(,%rbx,8), %rax
	leaq	(%rbp,%rax,2), %r9		/* Ap */
	movq	%rbp, %r10			/* r  */
	leaq	(%rbp,%rax), %r11		/* p  */
	movq	%rbx, %rdx
	cmpq	$4, %rdx
	jb	.Lc_tail
.Lc_loop:
	vmovupd	(%r8), %ymm0
	vmovupd	(%r9), %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10)
	vmovupd	%ymm0, (%r11)
	addq	$32, %r8
	addq	$32, %r9
	addq	$32, %r10
	addq	$32, %r11
	subq	$4, %rdx
	cmpq	$4, %rdx
	jae	.Lc_loop
.Lc_tail:
	testq	%rdx, %rdx
	jz	.Lc_done
.Lc_sl:
	vmovsd	(%r8), %xmm0
	vmovsd	(%r9), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10)
	vmovsd	%xmm0, (%r11)
	addq	$8, %r8
	addq	$8, %r9
	addq	$8, %r10
	addq	$8, %r11
	decq	%rdx
	jnz	.Lc_sl
.Lc_done:

	/* ---- rr = r . r ---- */
	movq	%rbp, %r8
	DOT2	%r8, %r8
	vmovsd	%xmm0, 24(%rsp)			/* rr */

	/* ---- main CG loop ---- */
.Liter:
	testq	%r15, %r15
	jz	.Ldone

	/* Ap = A p */
	leaq	(,%rbx,8), %rax
	leaq	(%rbp,%rax), %r8		/* p  */
	leaq	(%rbp,%rax,2), %r9		/* Ap */
	APPLY_A

	/* pap = p . Ap */
	leaq	(,%rbx,8), %rax
	leaq	(%rbp,%rax), %r8
	leaq	(%rbp,%rax,2), %r9
	DOT2	%r8, %r9			/* %xmm0 = pap */

	/* converged (or degenerate) when pap == 0 */
	vpxor	%xmm1, %xmm1, %xmm1
	vucomisd %xmm0, %xmm1
	je	.Ldone

	/* alpha = rr / pap */
	vmovsd	24(%rsp), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm15

	/* x += alpha * p */
	movq	0(%rsp), %r8			/* x */
	leaq	(,%rbx,8), %rax
	leaq	(%rbp,%rax), %r9		/* p */
	AXPY2	%r8, %r9

	/* r -= alpha * Ap   <=>  r += (-alpha) * Ap */
	vmulsd	.Lminus1(%rip), %xmm15, %xmm15
	movq	%rbp, %r8			/* r  */
	leaq	(,%rbx,8), %rax
	leaq	(%rbp,%rax,2), %r9		/* Ap */
	AXPY2	%r8, %r9

	/* rr_new = r . r */
	movq	%rbp, %r8
	DOT2	%r8, %r8			/* %xmm0 = rr_new */

	/* beta = rr_new / rr ; rr = rr_new */
	vmovsd	24(%rsp), %xmm1
	vdivsd	%xmm1, %xmm0, %xmm15
	vmovsd	%xmm0, 24(%rsp)

	/* p = beta * p + r */
	leaq	(,%rbx,8), %rax
	leaq	(%rbp,%rax), %r8		/* p */
	movq	%rbp, %r9			/* r */
	XPBY2	%r8, %r9

	decq	%r15
	jmp	.Liter

.Ldone:
	vmovsd	24(%rsp), %xmm0			/* return rr */
	addq	$56, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	cg, .-cg

	.section	.rodata
	.align	8
.Lsix:	.double	6.0, 6.0, 6.0, 6.0
.Lminus1:
	.double	-1.0

	.section	.note.GNU-stack,"",@progbits
