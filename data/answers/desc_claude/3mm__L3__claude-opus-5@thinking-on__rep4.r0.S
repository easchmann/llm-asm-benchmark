/* call-id: 489378
 * void mm3(long ni, long nj, long nk, long nl, long nm, double *E,
 *          const double *A, const double *B, double *F,
 *          const double *C, const double *D, double *G)
 *
 *   E = A*B   (ni x nj) = (ni x nk)*(nk x nj)
 *   F = C*D   (nj x nl) = (nj x nm)*(nm x nl)
 *   G = E*F   (ni x nl) = (ni x nj)*(nj x nl)
 */

	.text

/* ---- saved arguments (relative to %rbp) ---- */
	.set	O_NI, -48
	.set	O_NJ, -56
	.set	O_NK, -64
	.set	O_NL, -72
	.set	O_NM, -80
	.set	O_E,  -88
	.set	O_A,  -96
	.set	O_B,  -104
	.set	O_F,  -112
	.set	O_C,  -120
	.set	O_D,  -128
	.set	O_G,  -136
/* ---- kernel scratch locals ---- */
	.set	K_M,  -144		/* rows of result            */
	.set	K_A,  -152		/* base of left  matrix      */
	.set	K_C,  -160		/* base of result matrix     */
	.set	K_JS, -168		/* current col block start   */
	.set	K_JE, -176		/* current col block end     */

/* =========================================================================
 * KERNEL:  Cm = Am * Bm
 *   inputs:  K_M(%rbp) = m   (rows of result)
 *            %r11 = n  (cols of result / cols of Bm)
 *            %r12 = k  (inner dimension)
 *            %r13 = Am   (m x k, row major)
 *            %r14 = Bm   (k x n, row major)
 *            %r15 = Cm   (m x n, row major, written)
 *   clobbers: rax,rbx,rcx,rdx,rsi,rdi,r8-r15, ymm0-ymm8
 * ========================================================================= */
.macro	KERNEL
	mov	%r11, %rbx
	shl	$3, %rbx		/* n*8 = row stride of Bm and Cm */
	mov	%r12, %rcx
	shl	$3, %rcx		/* k*8 = row stride of Am        */
	mov	%r13, K_A(%rbp)
	mov	%r15, K_C(%rbp)
	movq	$0, K_JS(%rbp)

/* ---------- loop over blocks of output columns (512 bytes = 64 doubles) --- */
.Lblk\@:
	mov	K_JS(%rbp), %r10
	lea	512(%r10), %r11		/* tentative block end (bytes) */
	cmp	%rbx, %r11
	jbe	1f
	mov	%rbx, %r11		/* clamp to n*8 */
1:	mov	%r11, K_JE(%rbp)
	mov	K_M(%rbp), %r9		/* row counter   */
	mov	K_A(%rbp), %rdi		/* Am row ptr    */
	mov	K_C(%rbp), %rsi		/* Cm row ptr    */

	.p2align 4
.Li\@:
	mov	K_JS(%rbp), %r10	/* byte offset inside the row */

/* ---------------- 16 doubles (4 x ymm) at a time ------------------------- */
	mov	%r11, %r13
	sub	$128, %r13
	cmp	%r13, %r10
	jg	.Lj4p\@

	.p2align 4
.Lj16\@:
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3
	vxorpd	%xmm4, %xmm4, %xmm4
	mov	%r12, %r8		/* k counter      */
	mov	%rdi, %rax		/* &Am[i][0]      */
	lea	(%r14,%r10), %rdx	/* &Bm[0][j]      */
	.p2align 4
.Lk16\@:
	vbroadcastsd (%rax), %ymm0
	vmovupd	(%rdx), %ymm5
	vmovupd	32(%rdx), %ymm6
	vmovupd	64(%rdx), %ymm7
	vmovupd	96(%rdx), %ymm8
	vmulpd	%ymm0, %ymm5, %ymm5
	vmulpd	%ymm0, %ymm6, %ymm6
	vmulpd	%ymm0, %ymm7, %ymm7
	vmulpd	%ymm0, %ymm8, %ymm8
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	vaddpd	%ymm8, %ymm4, %ymm4
	add	$8, %rax
	add	%rbx, %rdx
	dec	%r8
	jnz	.Lk16\@
	vmovupd	%ymm1, (%rsi,%r10)
	vmovupd	%ymm2, 32(%rsi,%r10)
	vmovupd	%ymm3, 64(%rsi,%r10)
	vmovupd	%ymm4, 96(%rsi,%r10)
	add	$128, %r10
	cmp	%r13, %r10
	jle	.Lj16\@

/* ---------------- 4 doubles (1 x ymm) at a time -------------------------- */
.Lj4p\@:
	mov	%r11, %r13
	sub	$32, %r13
	cmp	%r13, %r10
	jg	.Lj1p\@
	.p2align 4
.Lj4\@:
	vxorpd	%xmm1, %xmm1, %xmm1
	mov	%r12, %r8
	mov	%rdi, %rax
	lea	(%r14,%r10), %rdx
.Lk4\@:
	vbroadcastsd (%rax), %ymm0
	vmovupd	(%rdx), %ymm5
	vmulpd	%ymm0, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	add	$8, %rax
	add	%rbx, %rdx
	dec	%r8
	jnz	.Lk4\@
	vmovupd	%ymm1, (%rsi,%r10)
	add	$32, %r10
	cmp	%r13, %r10
	jle	.Lj4\@

/* ---------------- scalar remainder --------------------------------------- */
.Lj1p\@:
	cmp	%r11, %r10
	jae	.Lirow\@
	.p2align 4
.Lj1\@:
	vxorpd	%xmm1, %xmm1, %xmm1
	mov	%r12, %r8
	mov	%rdi, %rax
	lea	(%r14,%r10), %rdx
.Lk1\@:
	vmovsd	(%rax), %xmm0
	vmulsd	(%rdx), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1
	add	$8, %rax
	add	%rbx, %rdx
	dec	%r8
	jnz	.Lk1\@
	vmovsd	%xmm1, (%rsi,%r10)
	add	$8, %r10
	cmp	%r11, %r10
	jb	.Lj1\@

.Lirow\@:
	add	%rcx, %rdi		/* next row of Am */
	add	%rbx, %rsi		/* next row of Cm */
	dec	%r9
	jnz	.Li\@

	mov	K_JE(%rbp), %rax
	mov	%rax, K_JS(%rbp)
	cmp	%rbx, %rax
	jb	.Lblk\@
.endm

/* ========================================================================= */
	.globl	mm3
	.type	mm3, @function
mm3:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$152, %rsp

	/* save all arguments */
	mov	%rdi, O_NI(%rbp)
	mov	%rsi, O_NJ(%rbp)
	mov	%rdx, O_NK(%rbp)
	mov	%rcx, O_NL(%rbp)
	mov	%r8,  O_NM(%rbp)
	mov	%r9,  O_E(%rbp)
	mov	16(%rbp), %rax		/* A */
	mov	%rax, O_A(%rbp)
	mov	24(%rbp), %rax		/* B */
	mov	%rax, O_B(%rbp)
	mov	32(%rbp), %rax		/* F */
	mov	%rax, O_F(%rbp)
	mov	40(%rbp), %rax		/* C */
	mov	%rax, O_C(%rbp)
	mov	48(%rbp), %rax		/* D */
	mov	%rax, O_D(%rbp)
	mov	56(%rbp), %rax		/* G */
	mov	%rax, O_G(%rbp)

	/* ---- E = A * B : m=ni, n=nj, k=nk ---- */
	mov	O_NI(%rbp), %rax
	mov	%rax, K_M(%rbp)
	mov	O_NJ(%rbp), %r11
	mov	O_NK(%rbp), %r12
	mov	O_A(%rbp), %r13
	mov	O_B(%rbp), %r14
	mov	O_E(%rbp), %r15
	KERNEL

	/* ---- F = C * D : m=nj, n=nl, k=nm ---- */
	mov	O_NJ(%rbp), %rax
	mov	%rax, K_M(%rbp)
	mov	O_NL(%rbp), %r11
	mov	O_NM(%rbp), %r12
	mov	O_C(%rbp), %r13
	mov	O_D(%rbp), %r14
	mov	O_F(%rbp), %r15
	KERNEL

	/* ---- G = E * F : m=ni, n=nl, k=nj ---- */
	mov	O_NI(%rbp), %rax
	mov	%rax, K_M(%rbp)
	mov	O_NL(%rbp), %r11
	mov	O_NJ(%rbp), %r12
	mov	O_E(%rbp), %r13
	mov	O_F(%rbp), %r14
	mov	O_G(%rbp), %r15
	KERNEL

	vzeroupper
	add	$152, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
