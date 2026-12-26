/*
 * void scal(long n, double a, double *x);
 *
 * for (long i = 0; i < n; i++)
 *     x[i] = a * x[i];
 *
 * System V AMD64:  rdi = n, xmm0 = a, rsi = x
 * GNU assembler, AT&T syntax.  Uses AVX/AVX2 (256-bit vectors).
 *
 * Bookkeeping: one ymm = 4 doubles = 32 bytes.
 *   - main loop : 4 ymm per iteration = 16 doubles = 128 bytes
 *   - leftover  : 1 ymm per iteration =  4 doubles =  32 bytes
 *   - tail      : n % 4 elements, scalar
 *   covered = 16*(n/4 rounded down in blocks of 4) ... = n exactly
 */

	.file	"scal.S"
	.text
	.p2align 4
	.globl	scal
	.type	scal, @function
scal:
	testq	%rdi, %rdi		/* nothing to do for n <= 0 */
	jle	.Ldone

	/*
	 * Build ymm0 = [a a a a] (all four 64-bit lanes).
	 * xmm0[63:0] keeps holding a for the scalar tail.
	 */
	vmovddup	%xmm0, %xmm0			/* xmm0 = [a a]        */
	vinsertf128	$1, %xmm0, %ymm0, %ymm0	/* ymm0 = [a a a a]    */

	movq	%rdi, %rcx
	shrq	$2, %rcx		/* rcx = n / 4 : number of 4-double blocks */
	movq	%rdi, %rdx
	andq	$3, %rdx		/* rdx = n % 4 : scalar tail count         */

	testq	%rcx, %rcx
	jz	.Ltail			/* n < 4 : only the scalar tail            */

	/* --- main loop: 4 blocks of 4 doubles = 16 doubles = 128 bytes --- */
.Lv4:
	cmpq	$4, %rcx
	jb	.Lv1

	vmovupd	(%rsi),   %ymm1
	vmovupd	32(%rsi), %ymm2
	vmovupd	64(%rsi), %ymm3
	vmovupd	96(%rsi), %ymm4

	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vmulpd	%ymm0, %ymm3, %ymm3
	vmulpd	%ymm0, %ymm4, %ymm4

	vmovupd	%ymm1, (%rsi)
	vmovupd	%ymm2, 32(%rsi)
	vmovupd	%ymm3, 64(%rsi)
	vmovupd	%ymm4, 96(%rsi)

	addq	$128, %rsi		/* 16 doubles * 8 bytes */
	subq	$4, %rcx		/* 4 blocks consumed   */
	jmp	.Lv4

	/* --- leftover 4-double blocks --- */
.Lv1:
	testq	%rcx, %rcx
	jz	.Ltail

	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi)

	addq	$32, %rsi		/* 4 doubles * 8 bytes */
	decq	%rcx
	jmp	.Lv1

	/* --- scalar tail: n % 4 elements --- */
.Ltail:
	testq	%rdx, %rdx
	jz	.Ldone
.Ls:
	vmulsd	(%rsi), %xmm0, %xmm1	/* xmm0[63:0] still holds a */
	vmovsd	%xmm1, (%rsi)
	addq	$8, %rsi
	decq	%rdx
	jne	.Ls

.Ldone:
	vzeroupper			/* avoid AVX->SSE transition penalties */
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
