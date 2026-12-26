	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* m */
	movq	%rsi, %r13		/* n */
	movq	%rdx, %r14		/* A */
	movq	%rcx, %r15		/* B */

	vmovapd	%xmm0, %xmm5		/* scalar alpha */
	vbroadcastsd %xmm0, %ymm4	/* four copies of alpha */

	leaq	0(,%r12,8), %r8		/* A row stride: 8*m */
	leaq	0(,%r13,8), %r9		/* B row stride: 8*n */

	movq	%r13, %rax
	andq	$-4, %rax		/* 4*floor(n/4) */
	leaq	0(,%rax,8), %r11	/* vector limit: 32*floor(n/4) */

	movq	%r15, %r10		/* start of B row i */
	xorl	%ebx, %ebx		/* i = 0 */

.Lrow_loop:
	movq	%r12, %rsi
	subq	%rbx, %rsi
	decq	%rsi			/* t = m-i-1 */
	testq	%rsi, %rsi
	jz	.Lrow_a_ready

	/* Initial A address: A + 8*((i+1)*m+i). */
	movq	%rbx, %rax
	incq	%rax
	imulq	%r12, %rax
	addq	%rbx, %rax
	leaq	(%r14,%rax,8), %rdi

.Lrow_a_ready:
	xorl	%ebp, %ebp		/* byte offset 8*j */

.Lvector_test:
	cmpq	%rbp, %r11
	jbe	.Lscalar_test

	vmovupd	(%r10,%rbp), %ymm0	/* accumulator: B[i,j..j+3] */
	testq	%rsi, %rsi
	jz	.Lvector_scale

	movq	%rdi, %rax		/* &A[i+1,i] */
	leaq	(%r10,%r9), %rcx	/* start of B row i+1 */
	movq	%rsi, %rdx		/* k-loop trip count */

.Lvector_k_loop:
	vbroadcastsd (%rax), %ymm1	/* A[k,i] */
	vmovupd	(%rcx,%rbp), %ymm2	/* B[k,j..j+3] */
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	addq	%r8, %rax		/* next A row, same column */
	addq	%r9, %rcx		/* next B row */
	decq	%rdx
	jnz	.Lvector_k_loop

.Lvector_scale:
	vmulpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10,%rbp)
	addq	$32, %rbp
	jmp	.Lvector_test

.Lscalar_test:
	cmpq	%rbp, %r9
	jbe	.Lrow_done

	vmovsd	(%r10,%rbp), %xmm0	/* accumulator: B[i,j] */
	testq	%rsi, %rsi
	jz	.Lscalar_scale

	movq	%rdi, %rax		/* &A[i+1,i] */
	leaq	(%r10,%r9), %rcx	/* start of B row i+1 */
	movq	%rsi, %rdx		/* k-loop trip count */

.Lscalar_k_loop:
	vmovsd	(%rax), %xmm1		/* A[k,i] */
	vmovsd	(%rcx,%rbp), %xmm2	/* B[k,j] */
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	addq	%r8, %rax
	addq	%r9, %rcx
	decq	%rdx
	jnz	.Lscalar_k_loop

.Lscalar_scale:
	vmulsd	%xmm5, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10,%rbp)
	addq	$8, %rbp
	jmp	.Lscalar_test

.Lrow_done:
	addq	%r9, %r10		/* advance to the next B row */
	incq	%rbx
	cmpq	%r12, %rbx
	jb	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	trmm, .-trmm

	.section	.note.GNU-stack,"",@progbits
