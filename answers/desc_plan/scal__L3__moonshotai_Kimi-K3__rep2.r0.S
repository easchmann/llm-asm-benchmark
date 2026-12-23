/* void scal(long n, double a, double *x)
 *
 * Arguments (System V AMD64):
 *   rdi = n   (long)
 *   xmm0 = a  (double)
 *   rsi = x   (double *)
 *
 * x[i] *= a for all i in [0, n). All instructions are VEX-encoded;
 * no calls are made and no callee-saved registers are touched.
 */
	.text
	.globl	scal
	.type	scal, @function

scal:
	/* ymm1 = (a, a, a, a) via AVX2 register-source broadcast */
	vbroadcastsd	%xmm0, %ymm1

	/* rax = n / 16  (main-loop iteration count) */
	movq	%rdi, %rax
	shrq	$4, %rax

	/* rcx = n % 16  (elements left over after the main loop) */
	movq	%rdi, %rcx
	andq	$15, %rcx

	/* ------- main loop: 16 elements (128 bytes) per iteration ------- */
	testq	%rax, %rax
	je	.Ltail_setup

	.p2align 4
.Lmain_loop:
	/* four independent load -> multiply -> store chains */
	vmovupd	0(%rsi), %ymm2
	vmovupd	32(%rsi), %ymm3
	vmovupd	64(%rsi), %ymm4
	vmovupd	96(%rsi), %ymm5
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vmulpd	%ymm1, %ymm4, %ymm4
	vmulpd	%ymm1, %ymm5, %ymm5
	vmovupd	%ymm2, 0(%rsi)
	vmovupd	%ymm3, 32(%rsi)
	vmovupd	%ymm4, 64(%rsi)
	vmovupd	%ymm5, 96(%rsi)
	addq	$128, %rsi
	decq	%rax
	jne	.Lmain_loop

.Ltail_setup:
	/* rdx = (n % 16) / 4  (vector-tail iteration count, 0..3) */
	movq	%rcx, %rdx
	shrq	$2, %rdx
	/* rcx = n % 4  (scalar-tail iteration count, 0..3) */
	andq	$3, %rcx

	/* ------- vector tail: 4 elements (32 bytes) per iteration ------- */
	testq	%rdx, %rdx
	je	.Lscalar_test

	.p2align 4
.Lvector_loop:
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi)
	addq	$32, %rsi
	decq	%rdx
	jne	.Lvector_loop

.Lscalar_test:
	/* ------- scalar tail: 1 element (8 bytes) per iteration ------- */
	testq	%rcx, %rcx
	je	.Ldone

	.p2align 4
.Lscalar_loop:
	vmovsd	(%rsi), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2	/* multiply by original scalar a */
	vmovsd	%xmm2, (%rsi)
	addq	$8, %rsi
	decq	%rcx
	jne	.Lscalar_loop

.Ldone:
	vzeroupper			/* clear dirty YMM upper halves for caller */
	ret

	.size	scal, .-scal

	.section .note.GNU-stack,"",@progbits
