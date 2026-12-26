/* jacobi-1d stencil, x86-64 System V, AVX
 *
 * void jacobi1d(long tsteps, long n, double *A, double *B)
 *
 *   for (t = 0; t < tsteps; t++) {
 *       for (i = 1; i < n-1; i++) B[i] = (A[i-1] + A[i] + A[i+1]) / 3.0;
 *       for (i = 1; i < n-1; i++) A[i] = (B[i-1] + B[i] + B[i+1]) / 3.0;
 *   }
 *
 * rdi = tsteps, rsi = n, rdx = A, rcx = B
 */

	.text

/* ---------------------------------------------------------------
 * KERNEL: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3   for i in 1..m
 *   %rax = src base, %r10 = dst base, %r11 = m (= n-2),
 *   %ymm3 = { 3.0, 3.0, 3.0, 3.0 }
 * clobbers %rsi, %r8, %r9, %ymm0, %ymm4
 * --------------------------------------------------------------- */
	.macro KERNEL
	mov	%r11, %rsi		/* remaining interior elements */
	lea	8(%rax), %r8		/* p -> src[i], i = 1          */
	lea	8(%r10), %r9		/* q -> dst[i], i = 1          */

	cmp	$8, %rsi
	jb	.Lv4\@

.Lv8loop\@:
	vmovupd	-8(%r8), %ymm0		/* src[i-1 .. i+2] */
	vmovupd	24(%r8), %ymm4		/* src[i+3 .. i+6] */
	vaddpd	(%r8), %ymm0, %ymm0	/* + src[i   .. i+3] */
	vaddpd	32(%r8), %ymm4, %ymm4	/* + src[i+4 .. i+7] */
	vaddpd	8(%r8), %ymm0, %ymm0	/* + src[i+1 .. i+4] */
	vaddpd	40(%r8), %ymm4, %ymm4	/* + src[i+5 .. i+8] */
	vdivpd	%ymm3, %ymm0, %ymm0
	vdivpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm0, (%r9)
	vmovupd	%ymm4, 32(%r9)
	add	$64, %r8
	add	$64, %r9
	sub	$8, %rsi
	cmp	$8, %rsi
	jae	.Lv8loop\@

.Lv4\@:
	cmp	$4, %rsi
	jb	.Ltail\@
	vmovupd	-8(%r8), %ymm0
	vaddpd	(%r8), %ymm0, %ymm0
	vaddpd	8(%r8), %ymm0, %ymm0
	vdivpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%r9)
	add	$32, %r8
	add	$32, %r9
	sub	$4, %rsi

.Ltail\@:
	test	%rsi, %rsi
	jz	.Lkdone\@

.Lsloop\@:
	vmovsd	-8(%r8), %xmm0
	vaddsd	(%r8), %xmm0, %xmm0
	vaddsd	8(%r8), %xmm0, %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9)
	add	$8, %r8
	add	$8, %r9
	dec	%rsi
	jnz	.Lsloop\@

.Lkdone\@:
	.endm

	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	cmp	$3, %rsi		/* need at least 3 elements */
	jl	.Lret
	test	%rdi, %rdi
	jle	.Lret

	mov	%rsi, %r11
	sub	$2, %r11		/* m = n - 2 interior elements */

	vbroadcastsd .Lthree(%rip), %ymm3

.Ltloop:
	/* phase 1: B[i] = avg(A[i-1], A[i], A[i+1]) */
	mov	%rdx, %rax		/* src = A */
	mov	%rcx, %r10		/* dst = B */
	KERNEL

	/* phase 2: A[i] = avg(B[i-1], B[i], B[i+1]) */
	mov	%rcx, %rax		/* src = B */
	mov	%rdx, %r10		/* dst = A */
	KERNEL

	dec	%rdi
	jnz	.Ltloop

	vzeroupper
.Lret:
	ret
	.size	jacobi1d, .-jacobi1d

	.section .rodata
	.align	8
.Lthree:
	.double	3.0

	.section .note.GNU-stack,"",@progbits
