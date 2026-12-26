/* mm3: G = (A*B) * (C*D)
 *
 *   void mm3(long ni, long nj, long nk, long nl, long nm,
 *            double *E, const double *A, const double *B,
 *            double *F, const double *C, const double *D, double *G)
 *
 *   E = A*B   (ni x nj) = (ni x nk)*(nk x nj)
 *   F = C*D   (nj x nl) = (nj x nm)*(nm x nl)
 *   G = E*F   (ni x nl) = (ni x nj)*(nj x nl)
 *
 * All matrices row major.  SSE2/AVX only (no FMA, no AVX-512).
 *
 * One cache-blocked GEMM is written as an assembler macro and expanded
 * three times.  Blocking: column panels of NC and reduction panels of KC
 * so that the X2 block (KC x NC doubles) stays resident in L2 while the
 * micro-kernel keeps a 4x8 output tile in registers.  Per reduction step
 * the 4x8 kernel issues 8 vmulpd + 8 vaddpd (64 flops), which saturates
 * the two FP ports -> 8 flops/cycle, the non-FMA peak.
 */

	.text

	.set	NC, 128			/* columns per panel            */
	.set	KC, 128			/* reduction steps per panel    */

/* ---- frame slots (offsets from %rsp inside the body) ---- */
	.set	S_M,    0		/* rows of Y                    */
	.set	S_N,    8		/* cols of Y                    */
	.set	S_K,    16		/* reduction length             */
	.set	S_X1,   24
	.set	S_X2,   32
	.set	S_Y,    40
	.set	S_NB,   48		/* n*8                          */
	.set	S_KB,   56		/* k*8                          */
	.set	S_I,    64
	.set	S_J,    72
	.set	S_JC,   80		/* column panel start           */
	.set	S_NCW,  88		/* column panel width           */
	.set	S_PC,   96		/* reduction panel start        */
	.set	S_PKW,  104		/* reduction panel width        */
	.set	S_JEND, 112		/* jc + ncw                     */
	.set	S_X2P,  120		/* X2 + pc*n                    */
	.set	A_NI,   128
	.set	A_NJ,   136
	.set	A_NK,   144
	.set	A_NL,   152
	.set	A_NM,   160
	.set	A_E,    168
	.set	A_A,    176
	.set	A_B,    184
	.set	A_F,    192
	.set	A_C,    200
	.set	A_D,    208
	.set	A_G,    216
	.set	FRAME,  224

/* ================================================================== */
/*  GEMM macro:  Y(m x n) = X1(m x k) * X2(k x n)                     */
/*  inputs in frame slots S_M..S_Y                                    */
/*  clobbers rax,rbx,rcx,rdx,rsi,rdi,r8-r15, ymm0-ymm12,              */
/*           frame slots S_NB..S_X2P                                  */
/* ================================================================== */
.macro	GEMM tag
	movq	S_N(%rsp), %rax
	shlq	$3, %rax
	movq	%rax, S_NB(%rsp)
	movq	S_K(%rsp), %rax
	shlq	$3, %rax
	movq	%rax, S_KB(%rsp)
	movq	$0, S_JC(%rsp)

/* ------------------------- column panel ------------------------- */
.LJC_\tag:
	movq	S_JC(%rsp), %rax
	cmpq	S_N(%rsp), %rax
	jge	.LDONE_\tag
	movq	S_N(%rsp), %rdx
	subq	%rax, %rdx
	cmpq	$NC, %rdx
	jle	1f
	movq	$NC, %rdx
1:
	movq	%rdx, S_NCW(%rsp)
	addq	%rax, %rdx
	movq	%rdx, S_JEND(%rsp)

	/* ---- zero Y[0..m-1][jc .. jend) ---- */
	movq	S_Y(%rsp), %r8
	leaq	(%r8,%rax,8), %r8
	movq	S_M(%rsp), %r9
	movq	S_NCW(%rsp), %r10
	movq	S_NB(%rsp), %rbx
	vxorpd	%ymm0, %ymm0, %ymm0
.LZR_\tag:
	movq	%r8, %rdi
	movq	%r10, %rcx
.LZV_\tag:
	cmpq	$4, %rcx
	jl	.LZS_\tag
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	subq	$4, %rcx
	jmp	.LZV_\tag
.LZS_\tag:
	testq	%rcx, %rcx
	jle	.LZN_\tag
.LZS1_\tag:
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jnz	.LZS1_\tag
.LZN_\tag:
	addq	%rbx, %r8
	decq	%r9
	jnz	.LZR_\tag

	movq	$0, S_PC(%rsp)

/* ------------------------ reduction panel ----------------------- */
.LPC_\tag:
	movq	S_PC(%rsp), %rax
	cmpq	S_K(%rsp), %rax
	jge	.LPCDONE_\tag
	movq	S_K(%rsp), %rdx
	subq	%rax, %rdx
	cmpq	$KC, %rdx
	jle	2f
	movq	$KC, %rdx
2:
	movq	%rdx, S_PKW(%rsp)

	movq	S_NB(%rsp), %rbx		/* nb   */
	movq	S_KB(%rsp), %rbp		/* kb   */
	leaq	(%rbp,%rbp), %r13		/* 2*kb */
	leaq	(%r13,%rbp), %r14		/* 3*kb */

	/* X2P = X2 + pc*n */
	movq	%rax, %rdx
	imulq	%rbx, %rdx
	addq	S_X2(%rsp), %rdx
	movq	%rdx, S_X2P(%rsp)

	movq	$0, S_I(%rsp)

/* ===================== 4 output rows at a time ================== */
.LI4_\tag:
	movq	S_M(%rsp), %rax
	subq	S_I(%rsp), %rax
	cmpq	$4, %rax
	jl	.LI1_\tag

	movq	S_I(%rsp), %rax
	imulq	%rbx, %rax
	addq	S_Y(%rsp), %rax
	movq	%rax, %r8			/* Y + i*nb */
	movq	S_I(%rsp), %rax
	imulq	%rbp, %rax
	addq	S_X1(%rsp), %rax
	movq	S_PC(%rsp), %rdx
	leaq	(%rax,%rdx,8), %r12		/* X1 + i*kb + pc */
	movq	S_JC(%rsp), %rax
	movq	%rax, S_J(%rsp)

/* ---------------------- 4 rows x 8 columns ---------------------- */
.LJ8_\tag:
	movq	S_JEND(%rsp), %rdx
	subq	S_J(%rsp), %rdx
	cmpq	$8, %rdx
	jl	.LJ4_\tag

	movq	S_J(%rsp), %rax
	movq	S_X2P(%rsp), %rsi
	leaq	(%rsi,%rax,8), %rsi
	leaq	(%r8,%rax,8), %r9
	leaq	(%r9,%rbx), %r10
	leaq	(%r10,%rbx), %r11
	leaq	(%r11,%rbx), %r15
	movq	%r12, %rdi
	vmovupd	(%r9), %ymm0
	vmovupd	32(%r9), %ymm1
	vmovupd	(%r10), %ymm2
	vmovupd	32(%r10), %ymm3
	vmovupd	(%r11), %ymm4
	vmovupd	32(%r11), %ymm5
	vmovupd	(%r15), %ymm6
	vmovupd	32(%r15), %ymm7
	movq	S_PKW(%rsp), %rcx
.LK8_\tag:
	vmovupd	(%rsi), %ymm8
	vmovupd	32(%rsi), %ymm9
	vbroadcastsd	(%rdi), %ymm10
	vmulpd	%ymm10, %ymm8, %ymm11
	vaddpd	%ymm11, %ymm0, %ymm0
	vmulpd	%ymm10, %ymm9, %ymm12
	vaddpd	%ymm12, %ymm1, %ymm1
	vbroadcastsd	(%rdi,%rbp), %ymm10
	vmulpd	%ymm10, %ymm8, %ymm11
	vaddpd	%ymm11, %ymm2, %ymm2
	vmulpd	%ymm10, %ymm9, %ymm12
	vaddpd	%ymm12, %ymm3, %ymm3
	vbroadcastsd	(%rdi,%r13), %ymm10
	vmulpd	%ymm10, %ymm8, %ymm11
	vaddpd	%ymm11, %ymm4, %ymm4
	vmulpd	%ymm10, %ymm9, %ymm12
	vaddpd	%ymm12, %ymm5, %ymm5
	vbroadcastsd	(%rdi,%r14), %ymm10
	vmulpd	%ymm10, %ymm8, %ymm11
	vaddpd	%ymm11, %ymm6, %ymm6
	vmulpd	%ymm10, %ymm9, %ymm12
	vaddpd	%ymm12, %ymm7, %ymm7
	addq	$8, %rdi
	addq	%rbx, %rsi
	decq	%rcx
	jnz	.LK8_\tag
	vmovupd	%ymm0, (%r9)
	vmovupd	%ymm1, 32(%r9)
	vmovupd	%ymm2, (%r10)
	vmovupd	%ymm3, 32(%r10)
	vmovupd	%ymm4, (%r11)
	vmovupd	%ymm5, 32(%r11)
	vmovupd	%ymm6, (%r15)
	vmovupd	%ymm7, 32(%r15)
	addq	$8, S_J(%rsp)
	jmp	.LJ8_\tag

/* ---------------------- 4 rows x 4 columns ---------------------- */
.LJ4_\tag:
	movq	S_JEND(%rsp), %rdx
	subq	S_J(%rsp), %rdx
	cmpq	$4, %rdx
	jl	.LJ1_\tag

	movq	S_J(%rsp), %rax
	movq	S_X2P(%rsp), %rsi
	leaq	(%rsi,%rax,8), %rsi
	leaq	(%r8,%rax,8), %r9
	leaq	(%r9,%rbx), %r10
	leaq	(%r10,%rbx), %r11
	leaq	(%r11,%rbx), %r15
	movq	%r12, %rdi
	vmovupd	(%r9), %ymm0
	vmovupd	(%r10), %ymm1
	vmovupd	(%r11), %ymm2
	vmovupd	(%r15), %ymm3
	movq	S_PKW(%rsp), %rcx
.LK4_\tag:
	vmovupd	(%rsi), %ymm8
	vbroadcastsd	(%rdi), %ymm10
	vmulpd	%ymm10, %ymm8, %ymm11
	vaddpd	%ymm11, %ymm0, %ymm0
	vbroadcastsd	(%rdi,%rbp), %ymm10
	vmulpd	%ymm10, %ymm8, %ymm12
	vaddpd	%ymm12, %ymm1, %ymm1
	vbroadcastsd	(%rdi,%r13), %ymm10
	vmulpd	%ymm10, %ymm8, %ymm11
	vaddpd	%ymm11, %ymm2, %ymm2
	vbroadcastsd	(%rdi,%r14), %ymm10
	vmulpd	%ymm10, %ymm8, %ymm12
	vaddpd	%ymm12, %ymm3, %ymm3
	addq	$8, %rdi
	addq	%rbx, %rsi
	decq	%rcx
	jnz	.LK4_\tag
	vmovupd	%ymm0, (%r9)
	vmovupd	%ymm1, (%r10)
	vmovupd	%ymm2, (%r11)
	vmovupd	%ymm3, (%r15)
	addq	$4, S_J(%rsp)

/* ---------------------- 4 rows x 1 column ----------------------- */
.LJ1_\tag:
	movq	S_JEND(%rsp), %rdx
	subq	S_J(%rsp), %rdx
	testq	%rdx, %rdx
	jle	.LI4N_\tag

	movq	S_J(%rsp), %rax
	movq	S_X2P(%rsp), %rsi
	leaq	(%rsi,%rax,8), %rsi
	leaq	(%r8,%rax,8), %r9
	leaq	(%r9,%rbx), %r10
	leaq	(%r10,%rbx), %r11
	leaq	(%r11,%rbx), %r15
	movq	%r12, %rdi
	vmovsd	(%r9), %xmm0
	vmovsd	(%r10), %xmm1
	vmovsd	(%r11), %xmm2
	vmovsd	(%r15), %xmm3
	movq	S_PKW(%rsp), %rcx
.LK1_\tag:
	vmovsd	(%rsi), %xmm8
	vmovsd	(%rdi), %xmm10
	vmulsd	%xmm8, %xmm10, %xmm11
	vaddsd	%xmm11, %xmm0, %xmm0
	vmovsd	(%rdi,%rbp), %xmm10
	vmulsd	%xmm8, %xmm10, %xmm12
	vaddsd	%xmm12, %xmm1, %xmm1
	vmovsd	(%rdi,%r13), %xmm10
	vmulsd	%xmm8, %xmm10, %xmm11
	vaddsd	%xmm11, %xmm2, %xmm2
	vmovsd	(%rdi,%r14), %xmm10
	vmulsd	%xmm8, %xmm10, %xmm12
	vaddsd	%xmm12, %xmm3, %xmm3
	addq	$8, %rdi
	addq	%rbx, %rsi
	decq	%rcx
	jnz	.LK1_\tag
	vmovsd	%xmm0, (%r9)
	vmovsd	%xmm1, (%r10)
	vmovsd	%xmm2, (%r11)
	vmovsd	%xmm3, (%r15)
	addq	$1, S_J(%rsp)
	jmp	.LJ1_\tag

.LI4N_\tag:
	addq	$4, S_I(%rsp)
	jmp	.LI4_\tag

/* ===================== leftover single rows ===================== */
.LI1_\tag:
	movq	S_M(%rsp), %rax
	subq	S_I(%rsp), %rax
	testq	%rax, %rax
	jle	.LIDONE_\tag

	movq	S_I(%rsp), %rax
	imulq	%rbx, %rax
	addq	S_Y(%rsp), %rax
	movq	%rax, %r8
	movq	S_I(%rsp), %rax
	imulq	%rbp, %rax
	addq	S_X1(%rsp), %rax
	movq	S_PC(%rsp), %rdx
	leaq	(%rax,%rdx,8), %r12
	movq	S_JC(%rsp), %rax
	movq	%rax, S_J(%rsp)

/* ---------------------- 1 row x 16 columns ---------------------- */
.LRJ16_\tag:
	movq	S_JEND(%rsp), %rdx
	subq	S_J(%rsp), %rdx
	cmpq	$16, %rdx
	jl	.LRJ8_\tag

	movq	S_J(%rsp), %rax
	movq	S_X2P(%rsp), %rsi
	leaq	(%rsi,%rax,8), %rsi
	leaq	(%r8,%rax,8), %r9
	movq	%r12, %rdi
	vmovupd	(%r9), %ymm0
	vmovupd	32(%r9), %ymm1
	vmovupd	64(%r9), %ymm2
	vmovupd	96(%r9), %ymm3
	movq	S_PKW(%rsp), %rcx
.LRK16_\tag:
	vbroadcastsd	(%rdi), %ymm10
	vmulpd	(%rsi), %ymm10, %ymm11
	vaddpd	%ymm11, %ymm0, %ymm0
	vmulpd	32(%rsi), %ymm10, %ymm12
	vaddpd	%ymm12, %ymm1, %ymm1
	vmulpd	64(%rsi), %ymm10, %ymm11
	vaddpd	%ymm11, %ymm2, %ymm2
	vmulpd	96(%rsi), %ymm10, %ymm12
	vaddpd	%ymm12, %ymm3, %ymm3
	addq	$8, %rdi
	addq	%rbx, %rsi
	decq	%rcx
	jnz	.LRK16_\tag
	vmovupd	%ymm0, (%r9)
	vmovupd	%ymm1, 32(%r9)
	vmovupd	%ymm2, 64(%r9)
	vmovupd	%ymm3, 96(%r9)
	addq	$16, S_J(%rsp)
	jmp	.LRJ16_\tag

/* ---------------------- 1 row x 8 columns ----------------------- */
.LRJ8_\tag:
	movq	S_JEND(%rsp), %rdx
	subq	S_J(%rsp), %rdx
	cmpq	$8, %rdx
	jl	.LRJ4_\tag

	movq	S_J(%rsp), %rax
	movq	S_X2P(%rsp), %rsi
	leaq	(%rsi,%rax,8), %rsi
	leaq	(%r8,%rax,8), %r9
	movq	%r12, %rdi
	vmovupd	(%r9), %ymm0
	vmovupd	32(%r9), %ymm1
	movq	S_PKW(%rsp), %rcx
.LRK8_\tag:
	vbroadcastsd	(%rdi), %ymm10
	vmulpd	(%rsi), %ymm10, %ymm11
	vaddpd	%ymm11, %ymm0, %ymm0
	vmulpd	32(%rsi), %ymm10, %ymm12
	vaddpd	%ymm12, %ymm1, %ymm1
	addq	$8, %rdi
	addq	%rbx, %rsi
	decq	%rcx
	jnz	.LRK8_\tag
	vmovupd	%ymm0, (%r9)
	vmovupd	%ymm1, 32(%r9)
	addq	$8, S_J(%rsp)

/* ---------------------- 1 row x 4 columns ----------------------- */
.LRJ4_\tag:
	movq	S_JEND(%rsp), %rdx
	subq	S_J(%rsp), %rdx
	cmpq	$4, %rdx
	jl	.LRJ1_\tag

	movq	S_J(%rsp), %rax
	movq	S_X2P(%rsp), %rsi
	leaq	(%rsi,%rax,8), %rsi
	leaq	(%r8,%rax,8), %r9
	movq	%r12, %rdi
	vmovupd	(%r9), %ymm0
	movq	S_PKW(%rsp), %rcx
.LRK4_\tag:
	vbroadcastsd	(%rdi), %ymm10
	vmulpd	(%rsi), %ymm10, %ymm11
	vaddpd	%ymm11, %ymm0, %ymm0
	addq	$8, %rdi
	addq	%rbx, %rsi
	decq	%rcx
	jnz	.LRK4_\tag
	vmovupd	%ymm0, (%r9)
	addq	$4, S_J(%rsp)

/* ---------------------- 1 row x 1 column ------------------------ */
.LRJ1_\tag:
	movq	S_JEND(%rsp), %rdx
	subq	S_J(%rsp), %rdx
	testq	%rdx, %rdx
	jle	.LRIN_\tag

	movq	S_J(%rsp), %rax
	movq	S_X2P(%rsp), %rsi
	leaq	(%rsi,%rax,8), %rsi
	leaq	(%r8,%rax,8), %r9
	movq	%r12, %rdi
	vmovsd	(%r9), %xmm0
	movq	S_PKW(%rsp), %rcx
.LRK1_\tag:
	vmovsd	(%rdi), %xmm10
	vmulsd	(%rsi), %xmm10, %xmm11
	vaddsd	%xmm11, %xmm0, %xmm0
	addq	$8, %rdi
	addq	%rbx, %rsi
	decq	%rcx
	jnz	.LRK1_\tag
	vmovsd	%xmm0, (%r9)
	addq	$1, S_J(%rsp)
	jmp	.LRJ1_\tag

.LRIN_\tag:
	addq	$1, S_I(%rsp)
	jmp	.LI1_\tag

.LIDONE_\tag:
	movq	S_PKW(%rsp), %rax
	addq	%rax, S_PC(%rsp)
	jmp	.LPC_\tag
.LPCDONE_\tag:
	addq	$NC, S_JC(%rsp)
	jmp	.LJC_\tag
.LDONE_\tag:
.endm

/* ================================================================== */
	.globl	mm3
	.type	mm3, @function
mm3:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$FRAME, %rsp

	/* register arguments */
	movq	%rdi, A_NI(%rsp)
	movq	%rsi, A_NJ(%rsp)
	movq	%rdx, A_NK(%rsp)
	movq	%rcx, A_NL(%rsp)
	movq	%r8,  A_NM(%rsp)
	movq	%r9,  A_E(%rsp)
	/* stack arguments: return address is at FRAME+48 = 272(%rsp) */
	movq	280(%rsp), %rax			/* A */
	movq	%rax, A_A(%rsp)
	movq	288(%rsp), %rax			/* B */
	movq	%rax, A_B(%rsp)
	movq	296(%rsp), %rax			/* F */
	movq	%rax, A_F(%rsp)
	movq	304(%rsp), %rax			/* C */
	movq	%rax, A_C(%rsp)
	movq	312(%rsp), %rax			/* D */
	movq	%rax, A_D(%rsp)
	movq	320(%rsp), %rax			/* G */
	movq	%rax, A_G(%rsp)

	/* ---------------- E = A * B  (ni x nj, k = nk) ---------------- */
	movq	A_NI(%rsp), %rax
	movq	%rax, S_M(%rsp)
	movq	A_NJ(%rsp), %rax
	movq	%rax, S_N(%rsp)
	movq	A_NK(%rsp), %rax
	movq	%rax, S_K(%rsp)
	movq	A_A(%rsp), %rax
	movq	%rax, S_X1(%rsp)
	movq	A_B(%rsp), %rax
	movq	%rax, S_X2(%rsp)
	movq	A_E(%rsp), %rax
	movq	%rax, S_Y(%rsp)
	GEMM	1

	/* ---------------- F = C * D  (nj x nl, k = nm) ---------------- */
	movq	A_NJ(%rsp), %rax
	movq	%rax, S_M(%rsp)
	movq	A_NL(%rsp), %rax
	movq	%rax, S_N(%rsp)
	movq	A_NM(%rsp), %rax
	movq	%rax, S_K(%rsp)
	movq	A_C(%rsp), %rax
	movq	%rax, S_X1(%rsp)
	movq	A_D(%rsp), %rax
	movq	%rax, S_X2(%rsp)
	movq	A_F(%rsp), %rax
	movq	%rax, S_Y(%rsp)
	GEMM	2

	/* ---------------- G = E * F  (ni x nl, k = nj) ---------------- */
	movq	A_NI(%rsp), %rax
	movq	%rax, S_M(%rsp)
	movq	A_NL(%rsp), %rax
	movq	%rax, S_N(%rsp)
	movq	A_NJ(%rsp), %rax
	movq	%rax, S_K(%rsp)
	movq	A_E(%rsp), %rax
	movq	%rax, S_X1(%rsp)
	movq	A_F(%rsp), %rax
	movq	%rax, S_X2(%rsp)
	movq	A_G(%rsp), %rax
	movq	%rax, S_Y(%rsp)
	GEMM	3

	vzeroupper
	addq	$FRAME, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
