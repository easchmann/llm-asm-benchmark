/* 2mm kernel:
 *   tmp = alpha * A * B      (ni x nj, A: ni x nk, B: nk x nj)
 *   D   = beta * D + tmp * C (D: ni x nl, C: nj x nl)
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * Both products are done by one shared macro-generated GEMM kernel:
 *   Cout[M x N] = scale * (Ain[M x K] * Bin[K x N]) + flag * (beta * Cout)
 * with lda = K, ldb = ldc = N.
 *
 * Register blocking: 4 rows x 4 columns (AVX, 256-bit), column tails are
 * handled with vmaskmovpd so no out-of-bounds access happens.
 */

	.text

/* ---- stack frame layout (relative to %rbp) ------------------------- */
	.set OFF_NI,    -48
	.set OFF_NJ,    -56
	.set OFF_NK,    -64
	.set OFF_NL,    -72
	.set OFF_TMP,   -80
	.set OFF_A,     -88
	.set OFF_B,     -96
	.set OFF_C,    -104
	.set OFF_D,    -112
	.set OFF_ALPHA,-120
	.set OFF_BETA, -128
/* kernel parameters */
	.set OFF_KM,   -136		/* M                              */
	.set OFF_KA,   -144		/* A base pointer                 */
	.set OFF_KB,   -152		/* B base pointer                 */
	.set OFF_KC,   -160		/* output base pointer            */
	.set OFF_KF,   -168		/* 0: store, 1: add beta*old      */

/* ---------------------------------------------------------------------
 * JB4: compute a 4(row) x 4(col) block of the output.
 *   in : %r13 = A row-block base, %r14 = C row-block base,
 *        %r15 = column byte offset, %rsi = N, %rdx = K,
 *        %ymm13 = mask (if masked), %ymm14 = scale, %ymm15 = beta
 *   clobbers: rax, rbx, rcx, rdi, r8, r10, r11, r12, ymm0-ymm8
 * --------------------------------------------------------------------- */
.macro JB4 id, masked
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	movq	OFF_KB(%rbp), %rbx	/* B base            */
	addq	%r15, %rbx		/* + column offset   */
	movq	%r13, %rcx		/* A[i0][0]          */
	movq	%rdx, %rax
	shlq	$3, %rax		/* lda in bytes      */
	leaq	(%rax,%rax,2), %rdi	/* 3*lda             */
	movq	%rdx, %r12		/* k counter         */
.LK4_\id:
	.if \masked
	vmaskmovpd (%rbx), %ymm13, %ymm8
	.else
	vmovupd	(%rbx), %ymm8
	.endif
	vbroadcastsd (%rcx), %ymm4
	vmulpd	%ymm8, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vbroadcastsd (%rcx,%rax), %ymm5
	vmulpd	%ymm8, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vbroadcastsd (%rcx,%rax,2), %ymm6
	vmulpd	%ymm8, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2
	vbroadcastsd (%rcx,%rdi), %ymm7
	vmulpd	%ymm8, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$8, %rcx
	leaq	(%rbx,%rsi,8), %rbx	/* next row of B     */
	decq	%r12
	jnz	.LK4_\id

	vmulpd	%ymm14, %ymm0, %ymm0
	vmulpd	%ymm14, %ymm1, %ymm1
	vmulpd	%ymm14, %ymm2, %ymm2
	vmulpd	%ymm14, %ymm3, %ymm3
	movq	%r14, %r10
	addq	%r15, %r10		/* &Cout[i0][j]      */
	movq	%rsi, %r8
	shlq	$3, %r8			/* ldc in bytes      */
	leaq	(%r8,%r8,2), %r11	/* 3*ldc             */
	cmpq	$0, OFF_KF(%rbp)
	je	.LS4_\id
	.if \masked
	vmaskmovpd (%r10), %ymm13, %ymm4
	vmaskmovpd (%r10,%r8), %ymm13, %ymm5
	vmaskmovpd (%r10,%r8,2), %ymm13, %ymm6
	vmaskmovpd (%r10,%r11), %ymm13, %ymm7
	.else
	vmovupd	(%r10), %ymm4
	vmovupd	(%r10,%r8), %ymm5
	vmovupd	(%r10,%r8,2), %ymm6
	vmovupd	(%r10,%r11), %ymm7
	.endif
	vmulpd	%ymm15, %ymm4, %ymm4
	vmulpd	%ymm15, %ymm5, %ymm5
	vmulpd	%ymm15, %ymm6, %ymm6
	vmulpd	%ymm15, %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
.LS4_\id:
	.if \masked
	vmaskmovpd %ymm0, %ymm13, (%r10)
	vmaskmovpd %ymm1, %ymm13, (%r10,%r8)
	vmaskmovpd %ymm2, %ymm13, (%r10,%r8,2)
	vmaskmovpd %ymm3, %ymm13, (%r10,%r11)
	.else
	vmovupd	%ymm0, (%r10)
	vmovupd	%ymm1, (%r10,%r8)
	vmovupd	%ymm2, (%r10,%r8,2)
	vmovupd	%ymm3, (%r10,%r11)
	.endif
.endm

/* ---------------------------------------------------------------------
 * JB1: compute a 1(row) x 4(col) block of the output.
 * --------------------------------------------------------------------- */
.macro JB1 id, masked
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	OFF_KB(%rbp), %rbx
	addq	%r15, %rbx
	movq	%r13, %rcx
	movq	%rdx, %r12
.LK1_\id:
	.if \masked
	vmaskmovpd (%rbx), %ymm13, %ymm8
	.else
	vmovupd	(%rbx), %ymm8
	.endif
	vbroadcastsd (%rcx), %ymm4
	vmulpd	%ymm8, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$8, %rcx
	leaq	(%rbx,%rsi,8), %rbx
	decq	%r12
	jnz	.LK1_\id

	vmulpd	%ymm14, %ymm0, %ymm0
	movq	%r14, %r10
	addq	%r15, %r10
	cmpq	$0, OFF_KF(%rbp)
	je	.LS1_\id
	.if \masked
	vmaskmovpd (%r10), %ymm13, %ymm4
	.else
	vmovupd	(%r10), %ymm4
	.endif
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
.LS1_\id:
	.if \masked
	vmaskmovpd %ymm0, %ymm13, (%r10)
	.else
	vmovupd	%ymm0, (%r10)
	.endif
.endm

/* ---------------------------------------------------------------------
 * GEMMK: full kernel.  %rsi = N, %rdx = K, parameters in the frame.
 *   clobbers: rax, rbx, rcx, rdi, r8, r9, r10, r11, r12, r13, r14, r15
 * --------------------------------------------------------------------- */
.macro GEMMK id, i1, i2, i3, i4
	movq	OFF_KM(%rbp), %r9	/* rows remaining        */
	movq	OFF_KA(%rbp), %r13	/* A row-block base      */
	movq	OFF_KC(%rbp), %r14	/* C row-block base      */
.LR4_\id:
	cmpq	$4, %r9
	jl	.LR1_\id
	xorq	%r15, %r15
.LJ4_\id:
	movq	%rsi, %r8
	shlq	$3, %r8
	subq	%r15, %r8		/* bytes left in row     */
	cmpq	$32, %r8
	jl	.LT4_\id
	JB4	\i1, 0
	addq	$32, %r15
	jmp	.LJ4_\id
.LT4_\id:
	testq	%r8, %r8
	jle	.LD4_\id
	leaq	mm2_maskbase(%rip), %rax
	negq	%r8
	addq	$32, %r8		/* (4-rem)*8             */
	vmovupd	(%rax,%r8), %ymm13
	JB4	\i2, 1
.LD4_\id:
	movq	%rdx, %rax
	shlq	$3, %rax
	leaq	(%r13,%rax,4), %r13	/* A += 4*lda            */
	movq	%rsi, %rax
	shlq	$3, %rax
	leaq	(%r14,%rax,4), %r14	/* C += 4*ldc            */
	subq	$4, %r9
	jmp	.LR4_\id

.LR1_\id:
	testq	%r9, %r9
	jle	.LDN_\id
	xorq	%r15, %r15
.LJ1_\id:
	movq	%rsi, %r8
	shlq	$3, %r8
	subq	%r15, %r8
	cmpq	$32, %r8
	jl	.LT1_\id
	JB1	\i3, 0
	addq	$32, %r15
	jmp	.LJ1_\id
.LT1_\id:
	testq	%r8, %r8
	jle	.LD1_\id
	leaq	mm2_maskbase(%rip), %rax
	negq	%r8
	addq	$32, %r8
	vmovupd	(%rax,%r8), %ymm13
	JB1	\i4, 1
.LD1_\id:
	leaq	(%r13,%rdx,8), %r13	/* A += lda              */
	leaq	(%r14,%rsi,8), %r14	/* C += ldc              */
	decq	%r9
	jmp	.LR1_\id
.LDN_\id:
.endm

/* ------------------------------------------------------------------- */
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$208, %rsp

	movq	%rdi, OFF_NI(%rbp)
	movq	%rsi, OFF_NJ(%rbp)
	movq	%rdx, OFF_NK(%rbp)
	movq	%rcx, OFF_NL(%rbp)
	movq	%r8,  OFF_TMP(%rbp)
	movq	%r9,  OFF_A(%rbp)
	movq	16(%rbp), %rax
	movq	%rax, OFF_B(%rbp)
	movq	24(%rbp), %rax
	movq	%rax, OFF_C(%rbp)
	movq	32(%rbp), %rax
	movq	%rax, OFF_D(%rbp)
	vmovsd	%xmm0, OFF_ALPHA(%rbp)
	vmovsd	%xmm1, OFF_BETA(%rbp)

/* ---- phase 1:  tmp = alpha * (A * B) ---- */
	movq	OFF_NI(%rbp), %rax
	movq	%rax, OFF_KM(%rbp)
	movq	OFF_A(%rbp), %rax
	movq	%rax, OFF_KA(%rbp)
	movq	OFF_B(%rbp), %rax
	movq	%rax, OFF_KB(%rbp)
	movq	OFF_TMP(%rbp), %rax
	movq	%rax, OFF_KC(%rbp)
	movq	$0, OFF_KF(%rbp)
	movq	OFF_NJ(%rbp), %rsi		/* N = nj */
	movq	OFF_NK(%rbp), %rdx		/* K = nk */
	vbroadcastsd OFF_ALPHA(%rbp), %ymm14
	vxorpd	%ymm15, %ymm15, %ymm15
	GEMMK	1, 11, 12, 13, 14

/* ---- phase 2:  D = beta * D + tmp * C ---- */
	movq	OFF_NI(%rbp), %rax
	movq	%rax, OFF_KM(%rbp)
	movq	OFF_TMP(%rbp), %rax
	movq	%rax, OFF_KA(%rbp)
	movq	OFF_C(%rbp), %rax
	movq	%rax, OFF_KB(%rbp)
	movq	OFF_D(%rbp), %rax
	movq	%rax, OFF_KC(%rbp)
	movq	$1, OFF_KF(%rbp)
	movq	OFF_NL(%rbp), %rsi		/* N = nl */
	movq	OFF_NJ(%rbp), %rdx		/* K = nj */
	vbroadcastsd mm2_one(%rip), %ymm14
	vbroadcastsd OFF_BETA(%rbp), %ymm15
	GEMMK	2, 21, 22, 23, 24

	vzeroupper
	addq	$208, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2

	.section .rodata
	.align 32
mm2_maskbase:
	.quad	-1, -1, -1, -1
	.quad	0, 0, 0, 0
	.align 8
mm2_one:
	.double	1.0
