	.text
	.globl	heat3d
	.type	heat3d, @function

/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * 7-point 3D heat stencil, double precision, AVX (4 doubles/vector).
 *
 * Register use after the prologue:
 *   rbx = n, rbp = n - 2, r12 = n*n, r13 = A, r14 = B, r15 = tsteps
 *   ymm15 = 0.125 broadcast
 *
 * Inside one phase (src -> dst):
 *   r10 = i, r11 = j
 *   r8  = &src(i,j,k)      r9 = &dst(i,j,k)
 *   rsi = &src(i,j-1,k)    rdi = &src(i,j+1,k)
 *   rcx = &src(i-1,j,k)    rax = &src(i+1,j,k)
 *   rdx = remaining k count
 *
 * The arithmetic is done in exactly the same order as the C code:
 *   ((0.125*(ip-2c+im) + 0.125*(jp-2c+jm)) + 0.125*(kp-2c+km)) + c
 * (multiplication by 2.0 and 0.125 is exact, so per-lane results are
 * bit-identical to the scalar C version).
 */

	.macro	PHASE	SREG, DREG
	mov	$1, %r10			/* i = 1 */
.Li\@:
	mov	$1, %r11			/* j = 1 */
.Lj\@:
	mov	%r10, %rax
	imul	%r12, %rax			/* i*n*n */
	mov	%r11, %rdx
	imul	%rbx, %rdx			/* j*n   */
	add	%rdx, %rax			/* (i*n + j)*n : index of (i,j,0) */
	lea	(\SREG, %rax, 8), %r8
	lea	(\DREG, %rax, 8), %r9
	mov	%rbx, %rcx
	shl	$3, %rcx			/* 8*n   : j stride in bytes */
	mov	%r12, %rdx
	shl	$3, %rdx			/* 8*n*n : i stride in bytes */
	add	$8, %r8				/* &src(i,j,1) */
	add	$8, %r9				/* &dst(i,j,1) */
	lea	(%r8, %rcx), %rdi		/* &src(i,j+1,k) */
	mov	%r8, %rsi
	sub	%rcx, %rsi			/* &src(i,j-1,k) */
	lea	(%r8, %rdx), %rax		/* &src(i+1,j,k) */
	mov	%r8, %rcx
	sub	%rdx, %rcx			/* &src(i-1,j,k) */
	mov	%rbp, %rdx			/* k count = n - 2 */
	cmp	$4, %rdx
	jl	.Ltail\@

	/* vectorized k loop, 4 elements per iteration */
.Lkv\@:
	vmovupd	(%r8), %ymm0			/* c  = src(i,j,k)   */
	vmovupd	-8(%r8), %ymm1			/* km = src(i,j,k-1) */
	vmovupd	8(%r8), %ymm2			/* kp = src(i,j,k+1) */
	vmovupd	(%rsi), %ymm3			/* jm = src(i,j-1,k) */
	vmovupd	(%rdi), %ymm4			/* jp = src(i,j+1,k) */
	vmovupd	(%rcx), %ymm5			/* im = src(i-1,j,k) */
	vmovupd	(%rax), %ymm6			/* ip = src(i+1,j,k) */
	vaddpd	%ymm0, %ymm0, %ymm7		/* 2*c (exact) */
	vsubpd	%ymm7, %ymm6, %ymm10		/* ip - 2c */
	vaddpd	%ymm5, %ymm10, %ymm10		/* (ip - 2c) + im */
	vmulpd	%ymm15, %ymm10, %ymm10		/* t1 = 0.125*(...) */
	vsubpd	%ymm7, %ymm4, %ymm11		/* jp - 2c */
	vaddpd	%ymm3, %ymm11, %ymm11		/* (jp - 2c) + jm */
	vmulpd	%ymm15, %ymm11, %ymm11		/* t2 */
	vsubpd	%ymm7, %ymm2, %ymm12		/* kp - 2c */
	vaddpd	%ymm1, %ymm12, %ymm12		/* (kp - 2c) + km */
	vmulpd	%ymm15, %ymm12, %ymm12		/* t3 */
	vaddpd	%ymm11, %ymm10, %ymm10		/* t1 + t2 */
	vaddpd	%ymm12, %ymm10, %ymm10		/* (t1 + t2) + t3 */
	vaddpd	%ymm0, %ymm10, %ymm10		/* ((t1+t2)+t3) + c */
	vmovupd	%ymm10, (%r9)
	add	$32, %r8
	add	$32, %rsi
	add	$32, %rdi
	add	$32, %rax
	add	$32, %rcx
	add	$32, %r9
	sub	$4, %rdx
	cmp	$4, %rdx
	jge	.Lkv\@

	/* scalar remainder: 0..3 elements */
.Ltail\@:
	test	%rdx, %rdx
	jle	.Ldone\@
.Lks\@:
	vmovsd	(%r8), %xmm0
	vmovsd	-8(%r8), %xmm1
	vmovsd	8(%r8), %xmm2
	vmovsd	(%rsi), %xmm3
	vmovsd	(%rdi), %xmm4
	vmovsd	(%rcx), %xmm5
	vmovsd	(%rax), %xmm6
	vaddpd	%xmm0, %xmm0, %xmm7
	vsubpd	%xmm7, %xmm6, %xmm10
	vaddpd	%xmm5, %xmm10, %xmm10
	vmulpd	%xmm15, %xmm10, %xmm10
	vsubpd	%xmm7, %xmm4, %xmm11
	vaddpd	%xmm3, %xmm11, %xmm11
	vmulpd	%xmm15, %xmm11, %xmm11
	vsubpd	%xmm7, %xmm2, %xmm12
	vaddpd	%xmm1, %xmm12, %xmm12
	vmulpd	%xmm15, %xmm12, %xmm12
	vaddpd	%xmm11, %xmm10, %xmm10
	vaddpd	%xmm12, %xmm10, %xmm10
	vaddpd	%xmm0, %xmm10, %xmm10
	vmovsd	%xmm10, (%r9)
	add	$8, %r8
	add	$8, %rsi
	add	$8, %rdi
	add	$8, %rax
	add	$8, %rcx
	add	$8, %r9
	dec	%rdx
	jnz	.Lks\@
.Ldone\@:
	inc	%r11
	cmp	%rbp, %r11			/* j <= n-2 ? */
	jle	.Lj\@
	inc	%r10
	cmp	%rbp, %r10			/* i <= n-2 ? */
	jle	.Li\@
	.endm

heat3d:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	mov	%rsi, %rbx			/* rbx = n */
	lea	-2(%rsi), %rbp			/* rbp = n - 2 */
	mov	%rsi, %r12
	imul	%rsi, %r12			/* r12 = n*n */
	mov	%rdx, %r13			/* r13 = A */
	mov	%rcx, %r14			/* r14 = B */
	mov	%rdi, %r15			/* r15 = tsteps */
	vbroadcastsd	.LC0125(%rip), %ymm15

.Ltstep:
	PHASE	%r13, %r14			/* B = stencil(A) */
	PHASE	%r14, %r13			/* A = stencil(B) */
	dec	%r15
	jnz	.Ltstep

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	heat3d, .-heat3d

	.section	.rodata.cst8, "aM", @progbits, 8
	.align	8
.LC0125:
	.double	0.125

	.section	.note.GNU-stack,"",@progbits
