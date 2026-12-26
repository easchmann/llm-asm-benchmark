/*
 *  double cg(long nx, long ny, long nz, long iters,
 *            const double *b, double *x, double *work);
 *
 *  Unpreconditioned conjugate gradient for the 3-D seven point Laplacian
 *
 *     (A u)(i,j,k) = 6 u(i,j,k)
 *          - u(i-1,j,k) - u(i+1,j,k)
 *          - u(i,j-1,k) - u(i,j+1,k)
 *          - u(i,j,k-1) - u(i,j,k+1)
 *
 *  where neighbours outside the grid count as zero.
 *
 *  work layout (3*nx*ny*nz doubles):
 *      r  = work + 0*n
 *      p  = work + 1*n
 *      Ap = work + 2*n
 *
 *  GNU assembler, AT&T syntax, x86-64 Linux, System V AMD64 ABI.
 *  SSE2 / AVX / AVX2 only.  No calls, no AVX-512.
 */

/* ===================================================================
 *  inner leaf loops
 *
 *  common register convention on entry:
 *      %rdi = pointer to source line  (nz doubles)
 *      %rsi = pointer to destination line
 *      %rax = number of doubles still to be processed
 *      %r14 = nz
 *  clobbers: %rax, %rdi, %rsi and vector registers only.
 * =================================================================== */

/* dst[k] = 6.0 * src[k] ------------------------------------------------ */
	.macro	LOOP6
.Ll6_v\@:
	cmpq	$4, %rax
	jb	.Ll6_s\@
	vmovupd	(%rdi), %ymm0
	vmulpd	.Lsix4(%rip), %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi)
	addq	$32, %rdi
	addq	$32, %rsi
	subq	$4, %rax
	jmp	.Ll6_v\@
.Ll6_s\@:
	testq	%rax, %rax
	jz	.Ll6_d\@
.Ll6_sl\@:
	vmovsd	(%rdi), %xmm0
	vmulsd	.Lsix(%rip), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi)
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rax
	jnz	.Ll6_sl\@
.Ll6_d\@:
	.endm

/* dst[k] -= src[k] ---------------------------------------------------- */
	.macro	LOOPSUB
.Lls_v\@:
	cmpq	$4, %rax
	jb	.Lls_s\@
	vmovupd	(%rsi), %ymm0
	vmovupd	(%rdi), %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi)
	addq	$32, %rdi
	addq	$32, %rsi
	subq	$4, %rax
	jmp	.Lls_v\@
.Lls_s\@:
	testq	%rax, %rax
	jz	.Lls_d\@
.Lls_sl\@:
	vmovsd	(%rsi), %xmm0
	vmovsd	(%rdi), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi)
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rax
	jnz	.Lls_sl\@
.Lls_d\@:
	.endm

/* dst[k] -= src[k-1] + src[k+1]   (end neighbours count as zero) ------- */
/* entry: %rdi = src line base, %rsi = dst line base                     */
	.macro	LOOPKNEI
	movq	%r14, %rax
	cmpq	$1, %rax
	je	.Llk_d\@
	/* k = 0 : out[0] -= u[1] */
	vmovsd	8(%rdi), %xmm0
	vmovsd	(%rsi), %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)
	/* k = nz-1 : out[nz-1] -= u[nz-2] */
	vmovsd	-8(%rsi,%rax,8), %xmm1
	vmovsd	-16(%rdi,%rax,8), %xmm0
	vsubsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, -8(%rsi,%rax,8)
	/* interior k = 1 .. nz-2 */
	leaq	8(%rdi), %rdi
	leaq	8(%rsi), %rsi
	subq	$2, %rax
.Llk_v\@:
	cmpq	$4, %rax
	jb	.Llk_s\@
	vmovupd	-8(%rdi), %ymm0
	vaddpd	8(%rdi), %ymm0, %ymm0
	vmovupd	(%rsi), %ymm1
	vsubpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi)
	addq	$32, %rdi
	addq	$32, %rsi
	subq	$4, %rax
	jmp	.Llk_v\@
.Llk_s\@:
	testq	%rax, %rax
	jz	.Llk_d\@
.Llk_sl\@:
	vmovsd	-8(%rdi), %xmm0
	vaddsd	8(%rdi), %xmm0, %xmm0
	vmovsd	(%rsi), %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rax
	jnz	.Llk_sl\@
.Llk_d\@:
	.endm

/* ===================================================================
 *  DOT2 A,B :  %xmm0 = sum_i A[i]*B[i]      (n doubles, count in %rbx)
 *  clobbers %rax,%rdi,%rsi and ymm0-3 / xmm0-3
 * =================================================================== */
	.macro	DOT2	A, B
	vpxor	%ymm0, %ymm0, %ymm0
	vpxor	%ymm1, %ymm1, %ymm1
	movq	\A, %rdi
	movq	\B, %rsi
	movq	%rbx, %rax
	cmpq	$8, %rax
	jb	.Ld2_4\@
.Ld2_8\@:
	vmovupd	(%rdi), %ymm2
	vmovupd	(%rsi), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	32(%rdi), %ymm2
	vmovupd	32(%rsi), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$64, %rdi
	addq	$64, %rsi
	subq	$8, %rax
	cmpq	$8, %rax
	jae	.Ld2_8\@
.Ld2_4\@:
	cmpq	$4, %rax
	jb	.Ld2_s\@
	vmovupd	(%rdi), %ymm2
	vmovupd	(%rsi), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$32, %rdi
	addq	$32, %rsi
	subq	$4, %rax
.Ld2_s\@:
	vpxor	%xmm3, %xmm3, %xmm3
	testq	%rax, %rax
	jz	.Ld2_h\@
.Ld2_sl\@:
	vmovsd	(%rdi), %xmm2
	vmulsd	(%rsi), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rax
	jnz	.Ld2_sl\@
.Ld2_h\@:
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm3, %xmm0, %xmm0
	.endm

/* ===================================================================
 *  AXPY2 D,S :  D[i] += %xmm15 * S[i]
 *  XPBY2 D,S :  D[i]  = %xmm15 * D[i] + S[i]
 *  clobbers %rax,%rdi,%rsi and ymm0-2 / xmm0-2
 * =================================================================== */
	.macro	AXPY2	D, S
	vunpcklpd	%xmm15, %xmm15, %xmm0
	vinsertf128	$1, %xmm0, %ymm0, %ymm0
	movq	\D, %rdi
	movq	\S, %rsi
	movq	%rbx, %rax
	cmpq	$4, %rax
	jb	.La2_s\@
.La2_v\@:
	vmovupd	(%rdi), %ymm1
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi)
	addq	$32, %rdi
	addq	$32, %rsi
	subq	$4, %rax
	cmpq	$4, %rax
	jae	.La2_v\@
.La2_s\@:
	testq	%rax, %rax
	jz	.La2_d\@
.La2_sl\@:
	vmovsd	(%rdi), %xmm1
	vmovsd	(%rsi), %xmm2
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi)
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rax
	jnz	.La2_sl\@
.La2_d\@:
	.endm

	.macro	XPBY2	D, S
	vunpcklpd	%xmm15, %xmm15, %xmm0
	vinsertf128	$1, %xmm0, %ymm0, %ymm0
	movq	\D, %rdi
	movq	\S, %rsi
	movq	%rbx, %rax
	cmpq	$4, %rax
	jb	.Lb2_s\@
.Lb2_v\@:
	vmovupd	(%rdi), %ymm1
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi)
	addq	$32, %rdi
	addq	$32, %rsi
	subq	$4, %rax
	cmpq	$4, %rax
	jae	.Lb2_v\@
.Lb2_s\@:
	testq	%rax, %rax
	jz	.Lb2_d\@
.Lb2_sl\@:
	vmovsd	(%rdi), %xmm1
	vmovsd	(%rsi), %xmm2
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi)
	addq	$8, %rdi
	addq	$8, %rsi
	decq	%rax
	jnz	.Lb2_sl\@
.Lb2_d\@:
	.endm

/* ===================================================================
 *  APPLY_A :  v = A u
 *  in  : %r8 = u, %r9 = v  (nx*ny*nz doubles each)
 *        %r12 = nx, %r13 = ny, %r14 = nz
 *  clobbers %rax,%rcx,%rdx,%rdi,%rsi,%r10,%r11 and vector registers
 * =================================================================== */
	.macro	APPLY_A
	movq	%r14, %r10
	shlq	$3, %r10			/* %r10 = 8*nz          */
	movq	%r13, %r11
	imulq	%r14, %r11
	shlq	$3, %r11			/* %r11 = 8*ny*nz       */

	xorq	%rdx, %rdx			/* i = 0                */
.Lap_i\@:
	xorq	%rcx, %rcx			/* j = 0                */
.Lap_j\@:
	/* ---- out = 6 * u --------------------------------------- */
	movq	%r8, %rdi
	movq	%r9, %rsi
	movq	%r14, %rax
	LOOP6

	/* ---- minus the neighbour at i-1 ------------------------ */
	testq	%rdx, %rdx
	je	.Lap_a\@
	movq	%r8, %rdi
	subq	%r11, %rdi
	movq	%r9, %rsi
	movq	%r14, %rax
	LOOPSUB
.Lap_a\@:
	/* ---- minus the neighbour at i+1 ------------------------ */
	leaq	1(%rdx), %rax
	cmpq	%r12, %rax
	jge	.Lap_b\@
	movq	%r8, %rdi
	addq	%r11, %rdi
	movq	%r9, %rsi
	movq	%r14, %rax
	LOOPSUB
.Lap_b\@:
	/* ---- minus the neighbour at j-1 ------------------------ */
	testq	%rcx, %rcx
	je	.Lap_c\@
	movq	%r8, %rdi
	subq	%r10, %rdi
	movq	%r9, %rsi
	movq	%r14, %rax
	LOOPSUB
.Lap_c\@:
	/* ---- minus the neighbour at j+1 ------------------------ */
	leaq	1(%rcx), %rax
	cmpq	%r13, %rax
	jge	.Lap_d\@
	movq	%r8, %rdi
	addq	%r10, %rdi
	movq	%r9, %rsi
	movq	%r14, %rax
	LOOPSUB
.Lap_d\@:
	/* ---- minus the k neighbours ---------------------------- */
	movq	%r8, %rdi
	movq	%r9, %rsi
	LOOPKNEI

	/* ---- next line ----------------------------------------- */
	addq	%r10, %r8
	addq	%r10, %r9
	incq	%rcx
	cmpq	%r13, %rcx
	jl	.Lap_j\@
	incq	%rdx
	cmpq	%r12, %rdx
	jl	.Lap_i\@
	.endm

/* =================================================================== */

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
	subq	$56, %rsp

	/* ---- arguments ---- */
	movq	%rdi, %r12			/* nx   */
	movq	%rsi, %r13			/* ny   */
	movq	%rdx, %r14			/* nz   */
	movq	%rcx, %r15			/* iters */
	movq	%r8,  8(%rsp)			/* b    */
	movq	%r9,  0(%rsp)			/* x    */
	movq	112(%rsp), %rbp			/* work */

	/* n = nx*ny*nz  (kept in %rbx) */
	movq	%r12, %rbx
	imulq	%r13, %rbx
	imulq	%r14, %rbx

	/* ---- Ap = A x ---- */
	movq	0(%rsp), %r8			/* u = x   */
	leaq	(,%rbx,8), %rax
	leaq	(%rbp,%rax,2), %r9		/* v = Ap = work + 2n */
	APPLY_A

	/* ---- r = b - A x ; p = r ---- */
	leaq	(,%rbx,8), %rax
	movq	8(%rsp), %rdi			/* b  */
	leaq	(%rbp,%rax,2), %rsi		/* Ap */
	movq	%rbp, %rdx			/* r  */
	leaq	(%rbp,%rax), %r10		/* p  */
	movq	%rbx, %rcx
.Linit_v:
	cmpq	$4, %rcx
	jb	.Linit_s
	vmovupd	(%rdi), %ymm0
	vmovupd	(%rsi), %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)
	vmovupd	%ymm0, (%r10)
	addq	$32, %rdi
	addq	$32, %rsi
	addq	$32, %rdx
	addq	$32, %r10
	subq	$4, %rcx
	jmp	.Linit_v
.Linit_s:
	testq	%rcx, %rcx
	jz	.Linit_d
.Linit_sl:
	vmovsd	(%rdi), %xmm0
	vmovsd	(%rsi), %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)
	vmovsd	%xmm0, (%r10)
	addq	$8, %rdi
	addq	$8, %rsi
	addq	$8, %rdx
	addq	$8, %r10
	decq	%rcx
	jnz	.Linit_sl
.Linit_d:

	/* ---- rr = r . r ---- */
	movq	%rbp, %r8
	movq	%rbp, %r9
	DOT2	%r8, %r9			/* %xmm0 = rr */
	vmovsd	%xmm0, 24(%rsp)			/* save rr   */

	/* ---- conjugate gradient iterations ---- */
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

	/* alpha = rr / pap */
	vmovsd	24(%rsp), %xmm1
	vdivsd	%xmm0, %xmm1, %xmm15		/* %xmm15 = alpha */

	/* x += alpha * p */
	leaq	(,%rbx,8), %rax
	movq	0(%rsp), %r8			/* x */
	leaq	(%rbp,%rax), %r9		/* p */
	AXPY2	%r8, %r9

	/* r -= alpha * Ap */
	vmulsd	.Lminus1(%rip), %xmm15, %xmm15
	leaq	(,%rbx,8), %rax
	movq	%rbp, %r8			/* r  */
	leaq	(%rbp,%rax,2), %r9		/* Ap */
	AXPY2	%r8, %r9

	/* rr_new = r . r */
	movq	%rbp, %r8
	movq	%rbp, %r9
	DOT2	%r8, %r9			/* %xmm0 = rr_new */

	/* beta = rr_new / rr ; rr = rr_new */
	vmovsd	24(%rsp), %xmm1
	vdivsd	%xmm1, %xmm0, %xmm15		/* %xmm15 = beta */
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
	.align	32
.Lsix4:	.double	6.0, 6.0, 6.0, 6.0
	.align	8
.Lsix:	.double	6.0
.Lminus1:
	.double	-1.0

	.section	.note.GNU-stack,"",@progbits
