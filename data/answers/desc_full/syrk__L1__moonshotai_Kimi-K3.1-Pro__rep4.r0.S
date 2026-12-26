	.text
	.globl	syrk
	.type	syrk, @function
	.p2align 4
syrk:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* r12 = n */
	movq	%rsi, %r13		/* r13 = m */
	movq	%rcx, %r15		/* r15 = A */
	movq	%rdx, %rdi		/* rdi = current C row */
	vmovapd	%xmm0, %xmm12		/* alpha */
	vmovapd	%xmm1, %xmm13		/* beta */

	leaq	(, %r13, 8), %rbx	/* A row stride in bytes */
	leaq	(, %r12, 8), %rbp	/* C row stride in bytes */

	xorl	%r8d, %r8d		/* i = 0 */
	movq	%r15, %r9		/* r9 = A[i] */

.Lrow_loop:
	movq	%rdi, %r10		/* r10 = &C[i][j] */
	movq	%r15, %r11		/* r11 = A[j] */
	leaq	1(%r8), %rsi		/* number of remaining columns: i + 1 */

	/* Compute two dot products at a time. */
.Lpair_test:
	cmpq	$2, %rsi
	jb	.Lsingle_test

	leaq	(%r11, %rbx), %r14	/* r14 = A[j+1] */
	xorl	%eax, %eax		/* k = 0 */
	movq	%r13, %rdx
	andq	$-4, %rdx		/* end of four-wide vector portion */

	vxorpd	%ymm2, %ymm2, %ymm2	/* dot product for column j */
	vxorpd	%ymm3, %ymm3, %ymm3	/* dot product for column j+1 */

	.p2align 4
.Lpair_vector_test:
	cmpq	%rdx, %rax
	jae	.Lpair_reduce

	vmovupd	(%r9, %rax, 8), %ymm0
	vmulpd	(%r11, %rax, 8), %ymm0, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	vmulpd	(%r14, %rax, 8), %ymm0, %ymm1
	vaddpd	%ymm1, %ymm3, %ymm3

	addq	$4, %rax
	jmp	.Lpair_vector_test

.Lpair_reduce:
	vextractf128 $1, %ymm2, %xmm0
	vaddpd	%xmm0, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

	vextractf128 $1, %ymm3, %xmm0
	vaddpd	%xmm0, %xmm3, %xmm3
	vhaddpd	%xmm3, %xmm3, %xmm3

.Lpair_tail_test:
	cmpq	%r13, %rax
	jae	.Lpair_store

	vmovsd	(%r9, %rax, 8), %xmm0
	vmulsd	(%r11, %rax, 8), %xmm0, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2
	vmulsd	(%r14, %rax, 8), %xmm0, %xmm1
	vaddsd	%xmm1, %xmm3, %xmm3

	incq	%rax
	jmp	.Lpair_tail_test

.Lpair_store:
	vmulsd	%xmm12, %xmm2, %xmm2
	vmulsd	%xmm12, %xmm3, %xmm3

	vmovsd	(%r10), %xmm0
	vmulsd	%xmm13, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%r10)

	vmovsd	8(%r10), %xmm0
	vmulsd	%xmm13, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, 8(%r10)

	addq	$16, %r10
	leaq	(%r11, %rbx, 2), %r11
	subq	$2, %rsi
	jmp	.Lpair_test

	/* Finish the final column when i + 1 is odd. */
.Lsingle_test:
	testq	%rsi, %rsi
	jz	.Lrow_done

	xorl	%eax, %eax
	movq	%r13, %rdx
	andq	$-4, %rdx
	vxorpd	%ymm2, %ymm2, %ymm2

	.p2align 4
.Lsingle_vector_test:
	cmpq	%rdx, %rax
	jae	.Lsingle_reduce

	vmovupd	(%r9, %rax, 8), %ymm0
	vmulpd	(%r11, %rax, 8), %ymm0, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2

	addq	$4, %rax
	jmp	.Lsingle_vector_test

.Lsingle_reduce:
	vextractf128 $1, %ymm2, %xmm0
	vaddpd	%xmm0, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2

.Lsingle_tail_test:
	cmpq	%r13, %rax
	jae	.Lsingle_store

	vmovsd	(%r9, %rax, 8), %xmm0
	vmulsd	(%r11, %rax, 8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2

	incq	%rax
	jmp	.Lsingle_tail_test

.Lsingle_store:
	vmulsd	%xmm12, %xmm2, %xmm2
	vmovsd	(%r10), %xmm0
	vmulsd	%xmm13, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%r10)

.Lrow_done:
	addq	%rbp, %rdi		/* next C row */
	addq	%rbx, %r9		/* next A row */
	incq	%r8
	cmpq	%r12, %r8
	jb	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
