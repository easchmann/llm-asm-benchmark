/* call-id: 072041 */
/* void scal(long n, double a, double *x)
 *   n    -> %rdi
 *   a    -> %xmm0
 *   x    -> %rsi
 *
 * x[i] = a * x[i]   for i in [0, n)
 */

	.text
	.globl	scal
	.type	scal, @function
	.align	16
scal:
	testq	%rdi, %rdi
	jle	.Ldone			/* n <= 0: nothing to do */

	vbroadcastsd %xmm0, %ymm1	/* ymm1 = { a, a, a, a } */

	xorq	%rax, %rax		/* i = 0 */

	/* ---- main loop: 16 elements (128 bytes) per iteration ---- */
	movq	%rdi, %rcx
	andq	$-16, %rcx		/* rcx = n & ~15 */
	jz	.Ltail4

	.align	16
.Lloop16:
	vmulpd	  (%rsi,%rax,8), %ymm1, %ymm2
	vmulpd	32(%rsi,%rax,8), %ymm1, %ymm3
	vmulpd	64(%rsi,%rax,8), %ymm1, %ymm4
	vmulpd	96(%rsi,%rax,8), %ymm1, %ymm5
	vmovupd	%ymm2,   (%rsi,%rax,8)
	vmovupd	%ymm3, 32(%rsi,%rax,8)
	vmovupd	%ymm4, 64(%rsi,%rax,8)
	vmovupd	%ymm5, 96(%rsi,%rax,8)
	addq	$16, %rax
	cmpq	%rcx, %rax
	jb	.Lloop16

	/* ---- 4 elements (32 bytes) per iteration ---- */
.Ltail4:
	movq	%rdi, %rcx
	andq	$-4, %rcx		/* rcx = n & ~3 */
	cmpq	%rcx, %rax
	jae	.Ltail1

	.align	16
.Lloop4:
	vmulpd	(%rsi,%rax,8), %ymm1, %ymm2
	vmovupd	%ymm2, (%rsi,%rax,8)
	addq	$4, %rax
	cmpq	%rcx, %rax
	jb	.Lloop4

	/* ---- scalar remainder ---- */
.Ltail1:
	cmpq	%rdi, %rax
	jae	.Lend

	.align	16
.Lloop1:
	vmulsd	(%rsi,%rax,8), %xmm0, %xmm2
	vmovsd	%xmm2, (%rsi,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Lloop1

.Lend:
	vzeroupper
.Ldone:
	ret

	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
