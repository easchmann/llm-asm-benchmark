/* jacobi1d: 3-point Jacobi stencil, x86-64 System V, AVX
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *   rdi = tsteps, rsi = n, rdx = A, rcx = B
 *
 * for (t = 0; t < tsteps; t++) {
 *     for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *     for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 * }
 */

	.text

/* ---------------------------------------------------------------
 * STENCIL src, dst
 *   m   in %r8  (number of interior points = n-2, >= 1)
 *   3.0 broadcast in %ymm3 (low lane also holds 3.0 for scalar use)
 *   clobbers %rax, %r9, %ymm0, %ymm1
 *
 * Element index i = j+1, so the three inputs for output dst[j+1]
 * live at src[j], src[j+1], src[j+2].
 * --------------------------------------------------------------- */
	.macro	STENCIL src, dst
	xor	%eax, %eax			/* j = 0 */

	/* ---- main loop: 8 doubles (two ymm) per iteration ---- */
	mov	%r8, %r9
	and	$-8, %r9			/* r9 = m & ~7 */
	test	%r9, %r9
	jz	2f
1:
	vmovupd	(\src,%rax,8), %ymm0		/* src[j   .. j+3] */
	vmovupd	32(\src,%rax,8), %ymm1		/* src[j+4 .. j+7] */
	vaddpd	8(\src,%rax,8), %ymm0, %ymm0	/* + src[j+1 ..] */
	vaddpd	40(\src,%rax,8), %ymm1, %ymm1
	vaddpd	16(\src,%rax,8), %ymm0, %ymm0	/* + src[j+2 ..] */
	vaddpd	48(\src,%rax,8), %ymm1, %ymm1
	vdivpd	%ymm3, %ymm0, %ymm0
	vdivpd	%ymm3, %ymm1, %ymm1
	vmovupd	%ymm0, 8(\dst,%rax,8)		/* dst[j+1 .. j+4] */
	vmovupd	%ymm1, 40(\dst,%rax,8)		/* dst[j+5 .. j+8] */
	add	$8, %rax
	cmp	%r9, %rax
	jb	1b
2:
	/* ---- 4-wide cleanup ---- */
	mov	%r8, %r9
	and	$-4, %r9			/* r9 = m & ~3 */
	cmp	%r9, %rax
	jae	5f
3:
	vmovupd	(\src,%rax,8), %ymm0
	vaddpd	8(\src,%rax,8), %ymm0, %ymm0
	vaddpd	16(\src,%rax,8), %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, 8(\dst,%rax,8)
	add	$4, %rax
	cmp	%r9, %rax
	jb	3b
5:
	/* ---- scalar tail ---- */
	cmp	%r8, %rax
	jae	6f
4:
	vmovsd	(\src,%rax,8), %xmm0
	vaddsd	8(\src,%rax,8), %xmm0, %xmm0
	vaddsd	16(\src,%rax,8), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, 8(\dst,%rax,8)
	add	$1, %rax
	cmp	%r8, %rax
	jb	4b
6:
	.endm

	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	/* r11 = tsteps ; r8 = n - 2 (interior count) */
	mov	%rdi, %r11
	lea	-2(%rsi), %r8

	test	%r11, %r11
	jle	.Ldone
	test	%r8, %r8
	jle	.Ldone

	vbroadcastsd	.LC3(%rip), %ymm3	/* 3.0 x4 */

.Louter:
	STENCIL	%rdx, %rcx			/* B[i] = (A[i-1]+A[i]+A[i+1])/3 */
	STENCIL	%rcx, %rdx			/* A[i] = (B[i-1]+B[i]+B[i+1])/3 */
	sub	$1, %r11
	jnz	.Louter

	vzeroupper
.Ldone:
	ret
	.size	jacobi1d, .-jacobi1d

	.section .rodata
	.align	8
.LC3:
	.quad	0x4008000000000000		/* 3.0 */

	.section .note.GNU-stack,"",@progbits
