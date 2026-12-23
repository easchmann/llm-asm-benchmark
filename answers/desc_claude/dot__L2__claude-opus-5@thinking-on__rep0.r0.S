/* call-id: 025941 */
/* double dot(long n, const double *x, const double *y)
 *   rdi = n, rsi = x, rdx = y, return in xmm0
 */
	.text
	.globl	dot
	.type	dot, @function
dot:
	vxorpd	%xmm0, %xmm0, %xmm0	/* accumulators (VEX zeroes upper 128 bits) */
	vxorpd	%xmm1, %xmm1, %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vxorpd	%xmm3, %xmm3, %xmm3

	xorl	%eax, %eax		/* i = 0 */

	movq	%rdi, %rcx
	subq	$16, %rcx		/* rcx = n - 16 */
	js	.Lafter16		/* n < 16  -> skip main loop */

	.p2align 4
.Lloop16:
	vmovupd	  (%rsi,%rax,8), %ymm4
	vmovupd	32(%rsi,%rax,8), %ymm5
	vmovupd	64(%rsi,%rax,8), %ymm6
	vmovupd	96(%rsi,%rax,8), %ymm7

	vmulpd	  (%rdx,%rax,8), %ymm4, %ymm4
	vmulpd	32(%rdx,%rax,8), %ymm5, %ymm5
	vmulpd	64(%rdx,%rax,8), %ymm6, %ymm6
	vmulpd	96(%rdx,%rax,8), %ymm7, %ymm7

	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$16, %rax
	cmpq	%rax, %rcx		/* while (i <= n-16) */
	jge	.Lloop16

.Lafter16:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	leaq	-4(%rdi), %rcx		/* rcx = n - 4 (may be negative) */
	.p2align 4
.Lchk4:
	cmpq	%rcx, %rax
	jg	.Lhoriz
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Lchk4

.Lhoriz:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	.p2align 4
.Lscalar:
	cmpq	%rdi, %rax
	jge	.Ldone
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	(%rdx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
