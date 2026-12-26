/* call-id: 599944 */
/* void trmv(long n, const double *L, const double *x, double *y)
 *   y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]      (lower triangular, incl. diagonal)
 *
 * Args: rdi = n, rsi = L, rdx = x, rcx = y
 */

	.text
	.globl	trmv
	.type	trmv, @function
trmv:
	testq	%rdi, %rdi
	jle	.Ldone

	pushq	%rbx

	movq	%rdi, %r8		/* n                     */
	movq	%rsi, %r9		/* row pointer = L + i*n  */
	xorq	%r10, %r10		/* i = 0                  */
	leaq	0(,%r8,8), %r11		/* row stride in bytes    */

.Lrow:
	leaq	1(%r10), %rbx		/* len = i + 1            */
	vxorpd	%ymm0, %ymm0, %ymm0	/* acc0                   */
	vxorpd	%ymm1, %ymm1, %ymm1	/* acc1                   */
	xorq	%rax, %rax		/* k = 0                  */

	movq	%rbx, %rsi
	subq	$8, %rsi		/* len - 8                */
	js	.Ltail4			/* fewer than 8 elements  */

	/* --- main loop: 8 doubles (2 x ymm) per iteration --- */
.Lloop8:
	vmovupd	(%r9,%rax,8), %ymm2
	vmovupd	32(%r9,%rax,8), %ymm3
	vmulpd	(%rdx,%rax,8), %ymm2, %ymm2
	vmulpd	32(%rdx,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$8, %rax
	cmpq	%rsi, %rax
	jbe	.Lloop8

.Ltail4:
	vaddpd	%ymm1, %ymm0, %ymm0

	/* --- one more group of 4 if it fits --- */
	leaq	4(%rax), %rsi
	cmpq	%rbx, %rsi
	ja	.Lhsum
	vmovupd	(%r9,%rax,8), %ymm2
	vmulpd	(%rdx,%rax,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$4, %rax

.Lhsum:
	/* horizontal sum of ymm0 into xmm0 (scalar) */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	/* --- scalar remainder (0..3 elements) --- */
.Lscalar:
	cmpq	%rbx, %rax
	jae	.Lstore
	vmovsd	(%r9,%rax,8), %xmm2
	vmulsd	(%rdx,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	incq	%rax
	jmp	.Lscalar

.Lstore:
	vmovsd	%xmm0, (%rcx,%r10,8)
	addq	%r11, %r9		/* next row               */
	incq	%r10
	cmpq	%r8, %r10
	jb	.Lrow

	vzeroupper
	popq	%rbx
.Ldone:
	ret
	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
