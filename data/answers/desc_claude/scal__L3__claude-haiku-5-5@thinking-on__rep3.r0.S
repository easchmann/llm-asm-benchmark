/* void scal(long n, double a, double *x)
 * n -> %rdi, a -> %xmm0, x -> %rsi
 * Multiplies x[0..n-1] by a in place. Uses AVX/AVX2 (VEX encoding), no AVX-512.
 */

	.text
	.globl	scal
	.type	scal, @function
scal:
	testq	%rdi, %rdi
	jle	.Ldone                  /* n <= 0: nothing to do */

	vbroadcastsd	%xmm0, %ymm0    /* ymm0 = {a, a, a, a} */

	movq	%rdi, %rax
	shrq	$3, %rax                /* rax = n / 8 blocks of 8 doubles */
	jz	.L4

.L8:
	vmovupd	(%rsi), %ymm1
	vmovupd	32(%rsi), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm1, (%rsi)
	vmovupd	%ymm2, 32(%rsi)
	addq	$64, %rsi
	decq	%rax
	jnz	.L8

.L4:
	testq	$4, %rdi
	jz	.L2
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi)
	addq	$32, %rsi

.L2:
	testq	$2, %rdi
	jz	.L1
	vmovupd	(%rsi), %xmm1
	vmulpd	%xmm0, %xmm1, %xmm1
	vmovupd	%xmm1, (%rsi)
	addq	$16, %rsi

.L1:
	testq	$1, %rdi
	jz	.Lend
	vmulsd	(%rsi), %xmm0, %xmm1
	vmovsd	%xmm1, (%rsi)

.Lend:
	vzeroupper
.Ldone:
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
