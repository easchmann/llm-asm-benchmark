/*
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 * System V AMD64: tsteps -> rdi, n -> rsi, A -> rdx, B -> rcx
 *
 * Per time step:
 *   B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0   for i = 1 .. n-2
 *   A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0   for i = 1 .. n-2
 *
 * Each sweep is vectorized with AVX (4 doubles per iteration) and the
 * remainder is handled scalar. Division by 3.0 is done with vdivp/sd so the
 * rounding matches the C reference exactly. Elements 0 and n-1 of A and B
 * are never written.
 */

	.section .rodata
	.balign 32
.Lthree:
	.double 3.0, 3.0, 3.0, 3.0

	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

/*
 * STENCIL src, dst : dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
 *
 * Clobbers: rax, rcx, r8-r11, xmm0. Uses %rsi (n), %ymm3 (3.0 broadcast).
 */
.macro STENCIL src, dst
	mov	%rsi, %rax
	sub	$2, %rax			/* m = n - 2 (elements to compute) */

	/* vector part: 4 doubles per iteration */
	mov	%rax, %rcx
	shr	$2, %rcx
	lea	(\src), %r8			/* &src[i-1] lane base            */
	lea	8(\src), %r9			/* &src[i]                        */
	lea	16(\src), %r10			/* &src[i+1]                      */
	lea	8(\dst), %r11			/* &dst[1]                        */
	jrcxz	91f
.Lv\@:
	vmovupd	(%r8), %ymm0
	vaddpd	(%r9), %ymm0, %ymm0
	vaddpd	(%r10), %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%r11)
	add	$32, %r8
	add	$32, %r9
	add	$32, %r10
	add	$32, %r11
	dec	%rcx
	jnz	.Lv\@
91:
	/* scalar remainder: up to 3 elements */
	mov	%rax, %rcx
	and	$3, %rcx
	jrcxz	92f
.Ls\@:
	vmovsd	(%r8), %xmm0
	vaddsd	(%r9), %xmm0, %xmm0
	vaddsd	(%r10), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%r11)
	add	$8, %r8
	add	$8, %r9
	add	$8, %r10
	add	$8, %r11
	dec	%rcx
	jnz	.Ls\@
92:
.endm

jacobi1d:
	push	%rbx
	push	%r12
	mov	%rdx, %rbx			/* rbx = A */
	mov	%rcx, %r12			/* r12 = B */
	vmovupd	.Lthree(%rip), %ymm3		/* ymm3 = {3.0, 3.0, 3.0, 3.0} */

.Ltloop:
	STENCIL	%rbx, %r12			/* B[i] = (A[i-1]+A[i]+A[i+1])/3 */
	STENCIL	%r12, %rbx			/* A[i] = (B[i-1]+B[i]+B[i+1])/3 */
	dec	%rdi
	jnz	.Ltloop

	pop	%r12
	pop	%rbx
	ret
.Lfe:
	.size	jacobi1d, .Lfe-jacobi1d
