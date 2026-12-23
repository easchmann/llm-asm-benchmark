/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI:  n -> rdi,  a -> xmm0,  x -> rsi
 *
 * Computes x[i] = a * x[i] for i = 0 .. n-1 (in place).
 * Uses AVX / AVX2 (256-bit vectors of 4 doubles) for the bulk and
 * VEX-encoded scalar SSE (vmulsd/vmovsd) for 1-3 tail elements.
 */

	.text
	.globl	scal
	.type	scal, @function
scal:
	.cfi_startproc

	/* Broadcast the scalar a over all four lanes of ymm0.
	 * The low lane of ymm0/xmm0 is still a, so the scalar tail can
	 * simply use xmm0 as the multiplier.                       */
	vbroadcastsd	%xmm0, %ymm0

	xorl	%ecx, %ecx		/* rcx = i = 0                        */
	movq	%rdi, %rax
	andq	$-4, %rax		/* rax = n & ~3 (vector end index)    */
	jz	.Lscalar		/* n < 4: nothing to do vector-wise   */

	/* ---- vector part: 4 doubles at a time (unaligned) ---- */
	.p2align 4
.Lvector:
	vmovupd	(%rsi,%rcx,8), %ymm1	/* ymm1  = x[i..i+3]                  */
	vmulpd	%ymm0, %ymm1, %ymm1	/* ymm1 *= a                          */
	vmovupd	%ymm1, (%rsi,%rcx,8)	/* x[i..i+3] = ymm1                   */
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvector

	/* ---- scalar tail: the remaining 1..3 elements ---- */
.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone

	.p2align 4
.Lscalar_loop:
	vmulsd	(%rsi,%rcx,8), %xmm0, %xmm1	/* xmm1 = x[i] * a        */
	vmovsd	%xmm1, (%rsi,%rcx,8)		/* x[i] = xmm1            */
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.cfi_endproc
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
