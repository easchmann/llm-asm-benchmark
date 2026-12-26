	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	/* System V AMD64 ABI argument mapping:
	   rdi = ni, rsi = nj, rdx = nk, xmm0 = alpha, xmm1 = beta,
	   rcx = C, r8 = A, r9 = B                                    */
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* r12 = ni */
	movq	%rsi, %r13		/* r13 = nj */
	movq	%rdx, %r14		/* r14 = nk */
	movq	%rcx, %r15		/* r15 = C  */
	/* r8 = A and r9 = B stay in place */

	vbroadcastsd	%xmm0, %ymm0	/* ymm0 = {alpha,alpha,alpha,alpha} */
	vbroadcastsd	%xmm1, %ymm1	/* ymm1 = {beta, beta, beta, beta}  */

	xorl	%ebx, %ebx		/* rbx = i = 0 */
.Louter:
	cmpq	%r12, %rbx
	jge	.Ldone			/* exit when i >= ni */

	/* r10 = Ci = C + 8*(i*nj) */
	movq	%rbx, %rax
	imulq	%r13, %rax
	leaq	(%r15,%rax,8), %r10

	/* r11 = Ai = A + 8*(i*nk) */
	movq	%rbx, %rax
	imulq	%r14, %rax
	leaq	(%r8,%rax,8), %r11

	/* ---- beta pass: C[i][j] *= beta for the whole row ---- */
	xorl	%ecx, %ecx		/* rcx = j = 0 */
.Lbeta4:
	leaq	4(%rcx), %rax
	cmpq	%r13, %rax
	jg	.Lbeta2			/* while (j + 4 <= nj) */
	vmovupd	(%r10,%rcx,8), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm3, (%r10,%rcx,8)
	addq	$4, %rcx
	jmp	.Lbeta4
.Lbeta2:				/* tail: 2 more elements left? */
	leaq	2(%rcx), %rax
	cmpq	%r13, %rax
	jg	.Lbeta1
	vmovupd	(%r10,%rcx,8), %xmm3
	vmulpd	%xmm1, %xmm3, %xmm3
	vmovupd	%xmm3, (%r10,%rcx,8)
	addq	$2, %rcx
.Lbeta1:				/* tail: 1 more element left? */
	cmpq	%r13, %rcx
	jge	.Lbetadone
	vmovsd	(%r10,%rcx,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%r10,%rcx,8)
.Lbetadone:

	/* ---- k loop: C[i][j] += alpha*A[i][k]*B[k][j] ---- */
	xorl	%esi, %esi		/* rsi = k = 0 */
.Lkloop:
	cmpq	%r14, %rsi
	jge	.Lkdone			/* exit when k >= nk */

	/* rdx = Bk = B + 8*(k*nj) */
	movq	%rsi, %rax
	imulq	%r13, %rax
	leaq	(%r9,%rax,8), %rdx

	/* ymm2 = broadcast(alpha * A[i][k]) */
	vmovsd	(%r11,%rsi,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vbroadcastsd	%xmm2, %ymm2

	xorl	%ecx, %ecx		/* rcx = j = 0 */
.Linner4:
	leaq	4(%rcx), %rax
	cmpq	%r13, %rax
	jg	.Linner2		/* while (j + 4 <= nj) */
	vmovupd	(%r10,%rcx,8), %ymm3	/* C[i][j..j+3] */
	vmovupd	(%rdx,%rcx,8), %ymm4	/* B[k][j..j+3] */
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3
	vmovupd	%ymm3, (%r10,%rcx,8)
	addq	$4, %rcx
	jmp	.Linner4
.Linner2:				/* tail: 2 more elements left? */
	leaq	2(%rcx), %rax
	cmpq	%r13, %rax
	jg	.Linner1
	vmovupd	(%r10,%rcx,8), %xmm3
	vmovupd	(%rdx,%rcx,8), %xmm4
	vmulpd	%xmm2, %xmm4, %xmm4
	vaddpd	%xmm4, %xmm3, %xmm3
	vmovupd	%xmm3, (%r10,%rcx,8)
	addq	$2, %rcx
.Linner1:				/* tail: 1 more element left? */
	cmpq	%r13, %rcx
	jge	.Linnerdone
	vmovsd	(%r10,%rcx,8), %xmm3
	vmovsd	(%rdx,%rcx,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r10,%rcx,8)
.Linnerdone:

	incq	%rsi
	jmp	.Lkloop
.Lkdone:

	incq	%rbx
	jmp	.Louter
.Ldone:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
