	.text
	.globl	gesummv
	.type	gesummv, @function

/* void gesummv(long n, double alpha, double beta,
 *               const double *A, const double *B,
 *               double *tmp, const double *x, double *y)
 *
 * rdi = n, xmm0 = alpha, xmm1 = beta,
 * rsi = A, rdx = B, rcx = tmp (unused), r8 = x, r9 = y
 *
 * Computes y[i] = alpha * dot(A[i], x) + beta * dot(B[i], x)
 */
gesummv:
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	/* broadcast alpha into ymm2, beta into ymm3 */
	vbroadcastsd	%xmm0, %ymm2
	vbroadcastsd	%xmm1, %ymm3

	testq	%rdi, %rdi
	jle	.Ldone

	xorl	%ebx, %ebx		/* i = 0 */

.Louter:
	/* r12 = A + i*n, r13 = B + i*n (byte addresses) */
	movq	%rbx, %rax
	imulq	%rdi, %rax		/* rax = i*n */
	leaq	(%rsi,%rax,8), %r12
	leaq	(%rdx,%rax,8), %r13

	vxorpd	%ymm4, %ymm4, %ymm4	/* accumulator for A row */
	vxorpd	%ymm5, %ymm5, %ymm5	/* accumulator for B row */

	movq	%rdi, %r11
	andq	$-4, %r11		/* n rounded down to multiple of 4 */
	xorl	%r10d, %r10d		/* j = 0 */

	cmpq	%r11, %r10
	jae	.Lreduce

	/* vector loop: 4 doubles at a time */
.Lloop4:
	vmovupd	(%r12,%r10,8), %ymm0
	vmulpd	(%r8,%r10,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4

	vmovupd	(%r13,%r10,8), %ymm1
	vmulpd	(%r8,%r10,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm5, %ymm5

	addq	$4, %r10
	cmpq	%r11, %r10
	jb	.Lloop4

.Lreduce:
	/* horizontal sum of ymm4 -> low lane of xmm4 */
	vextractf128	$1, %ymm4, %xmm0
	vaddpd	%xmm0, %xmm4, %xmm4
	vunpckhpd	%xmm4, %xmm4, %xmm0
	vaddsd	%xmm0, %xmm4, %xmm4

	/* horizontal sum of ymm5 -> low lane of xmm5 */
	vextractf128	$1, %ymm5, %xmm1
	vaddpd	%xmm1, %xmm5, %xmm5
	vunpckhpd	%xmm5, %xmm5, %xmm1
	vaddsd	%xmm1, %xmm5, %xmm5

	/* scalar tail: for (; j < n; j++) */
.Ltail:
	cmpq	%rdi, %r10
	jae	.Lcombine
	vmovsd	(%r12,%r10,8), %xmm0
	vmulsd	(%r8,%r10,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm4, %xmm4
	vmovsd	(%r13,%r10,8), %xmm1
	vmulsd	(%r8,%r10,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm5, %xmm5
	addq	$1, %r10
	jmp	.Ltail

.Lcombine:
	vmulsd	%xmm4, %xmm2, %xmm4	/* alpha * sumA */
	vmulsd	%xmm5, %xmm3, %xmm5	/* beta  * sumB */
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%rbx,8)	/* y[i] = alpha*sumA + beta*sumB */

	addq	$1, %rbx
	cmpq	%rdi, %rbx
	jb	.Louter

.Ldone:
	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
