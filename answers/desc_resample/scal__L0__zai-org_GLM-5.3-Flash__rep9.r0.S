/* scal: x[i] = a * x[i] for i = 0 .. n-1
 * void scal(long n, double a, double *x)
 * System V AMD64: n -> rdi, a -> xmm0, x -> rsi
 */
	.text
	.globl	scal
	.type	scal, @function
scal:
	/* broadcast scalar multiplier to all lanes */
	vbroadcastsd	%xmm0, %ymm1

	/* remaining element count */
	movq	%rdi, %rax

	/* main loop: 8 doubles per iteration via two AVX ops */
	cmp	$4, %rax
	jb	.Ltail

.Lvec_loop:
	vmulpd	(%rsi), %ymm1, %ymm2
	vmulpd	32(%rsi), %ymm1, %ymm3
	vmovupd	%ymm2, (%rsi)
	vmovupd	%ymm3, 32(%rsi)
	addq	$64, %rsi
	subq	$8, %rax
	cmp	$4, %rax
	jae	.Lvec_loop

.Ltail:
	/* scalar loop for remaining 0-3 elements */
	testq	%rax, %rax
	jz	.Ldone

.Ltail_loop:
	vmovsd	(%rsi), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi)
	addq	$8, %rsi
	decq	%rax
	jnz	.Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal
