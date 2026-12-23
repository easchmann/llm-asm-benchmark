/* scal: x = a * x, in place.
 * void scal(long n, double a, double *x)
 *   %rdi = n, %xmm0 = a, %rsi = x
 *
 * Strategy: broadcast a into %ymm2 (AVX2), multiply 4 doubles per
 * iteration with vmovupd/vmulpd, then handle the 0-3 leftover
 * elements with scalar vmovsd/vmulsd. No out-of-bounds accesses.
 *
 * IMPORTANT: %xmm0 must survive to the tail loop (it holds a).
 * %xmm0 is the low half of %ymm0, so the main loop must NOT use
 * %ymm0 as scratch; it uses %ymm3 instead.
 */
	.text
	.globl	scal
	.type	scal, @function
scal:
	movq	%rdi, %rcx
	andq	$-4, %rcx		/* rcx = n & ~3: bound for the 4-wide loop */
	vbroadcastsd %xmm0, %ymm2	/* ymm2 = [a, a, a, a] (AVX2) */
	xorl	%eax, %eax		/* i = 0 (element index) */

	/* main loop entry check: skip entirely when n < 4 (rcx == 0) */
	cmpq	%rcx, %rax
	jae	.Ltail_check

	.p2align 4
.Lmain_loop:				/* processes x[i..i+3], 32 bytes/iter */
	vmovupd	(%rsi,%rax,8), %ymm3	/* ymm3: scratch (ymm0 would clobber a) */
	vmulpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%rsi,%rax,8)
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lmain_loop
	/* on exit: rax == rcx == largest multiple of 4 <= n; xmm0 intact */

.Ltail_check:
	cmpq	%rdi, %rax		/* skip tail when n is a multiple of 4 */
	jae	.Ldone

.Ltail_loop:				/* processes x[i], 8 bytes/iter */
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1	/* xmm0 still holds the original a */
	vmovsd	%xmm1, (%rsi,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Ltail_loop
	/* runs exactly n % 4 times (0..3); on exit: rax == n */

.Ldone:
	vzeroupper			/* avoid AVX/SSE transition penalties */
	ret
	.size	scal, .-scal

	.section .note.GNU-stack,"",@progbits
