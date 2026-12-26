	.text
	.globl	mm2
	.type	mm2, @function
	.p2align	4
mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Preserve the sizes and scalar arguments. */
	movq	%rdi, %r12		/* ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* nl */
	vmovapd	%xmm0, %xmm14		/* alpha */
	vmovapd	%xmm1, %xmm15		/* beta */

	/* Phase 1: tmp[i,j] = sum_k alpha*A[i,k]*B[k,j]. */
	movq	%r9, %rdi		/* current A row */
	movq	%r8, %rsi		/* current tmp row */
	movq	16(%rbp), %r10		/* B base */
	movq	%r13, %r11
	shlq	$3, %r11		/* 8*nj: B/tmp row stride */
	movq	%r13, %r9
	andq	$-4, %r9		/* nj rounded down to a multiple of 4 */
	xorl	%ebx, %ebx		/* i = 0 */

.Lp1_row_test:
	cmpq	%r12, %rbx
	jge	.Lp2_setup
	xorl	%edx, %edx		/* j = 0 */

.Lp1_vector_col_test:
	cmpq	%r9, %rdx
	jge	.Lp1_scalar_col_test

	vxorpd	%ymm0, %ymm0, %ymm0	/* four accumulators */
	leaq	(%r10,%rdx,8), %rax	/* &B[0,j] */
	xorl	%ecx, %ecx		/* k = 0 */

.Lp1_vector_k_test:
	cmpq	%r14, %rcx
	jge	.Lp1_vector_store

	vmovsd	(%rdi,%rcx,8), %xmm1
	vmulsd	%xmm14, %xmm1, %xmm1	/* alpha*A[i,k] */
	vbroadcastsd %xmm1, %ymm1
	vmovupd	(%rax), %ymm2		/* B[k,j..j+3] */
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	addq	%r11, %rax		/* next B row */
	incq	%rcx
	jmp	.Lp1_vector_k_test

.Lp1_vector_store:
	vmovupd	%ymm0, (%rsi,%rdx,8)
	addq	$4, %rdx
	jmp	.Lp1_vector_col_test

.Lp1_scalar_col_test:
	cmpq	%r13, %rdx
	jge	.Lp1_row_done

	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%r10,%rdx,8), %rax	/* &B[0,j] */
	xorl	%ecx, %ecx		/* k = 0 */

.Lp1_scalar_k_test:
	cmpq	%r14, %rcx
	jge	.Lp1_scalar_store

	vmovsd	(%rdi,%rcx,8), %xmm1
	vmulsd	%xmm14, %xmm1, %xmm1	/* alpha*A[i,k] */
	vmovsd	(%rax), %xmm2		/* B[k,j] */
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	addq	%r11, %rax
	incq	%rcx
	jmp	.Lp1_scalar_k_test

.Lp1_scalar_store:
	vmovsd	%xmm0, (%rsi,%rdx,8)
	incq	%rdx
	jmp	.Lp1_scalar_col_test

.Lp1_row_done:
	leaq	(%rdi,%r14,8), %rdi	/* advance A by nk elements */
	addq	%r11, %rsi		/* advance tmp by nj elements */
	incq	%rbx
	jmp	.Lp1_row_test

	/* Phase 2: D[i,j] = beta*D[i,j] + sum_k tmp[i,k]*C[k,j]. */
.Lp2_setup:
	movq	24(%rbp), %r9		/* C base */
	movq	32(%rbp), %r10		/* D base */
	movq	%r8, %rdi		/* current tmp row; r8 still holds tmp */
	movq	%r10, %rsi		/* current D row */
	movq	%r15, %r11
	shlq	$3, %r11		/* 8*nl: C/D row stride */
	movq	%r15, %r8
	andq	$-4, %r8		/* nl rounded down to a multiple of 4 */
	xorl	%ebx, %ebx		/* i = 0 */

.Lp2_row_test:
	cmpq	%r12, %rbx
	jge	.Ldone
	xorl	%edx, %edx		/* j = 0 */

.Lp2_vector_col_test:
	cmpq	%r8, %rdx
	jge	.Lp2_scalar_col_test

	vmovupd	(%rsi,%rdx,8), %ymm0	/* D[i,j..j+3] */
	vbroadcastsd %xmm15, %ymm1
	vmulpd	%ymm1, %ymm0, %ymm0	/* scale D by beta once */
	leaq	(%r9,%rdx,8), %rax	/* &C[0,j] */
	xorl	%ecx, %ecx		/* k = 0 */

.Lp2_vector_k_test:
	cmpq	%r13, %rcx
	jge	.Lp2_vector_store

	vmovsd	(%rdi,%rcx,8), %xmm1	/* tmp[i,k] */
	vbroadcastsd %xmm1, %ymm1
	vmovupd	(%rax), %ymm2		/* C[k,j..j+3] */
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	addq	%r11, %rax		/* next C row */
	incq	%rcx
	jmp	.Lp2_vector_k_test

.Lp2_vector_store:
	vmovupd	%ymm0, (%rsi,%rdx,8)
	addq	$4, %rdx
	jmp	.Lp2_vector_col_test

.Lp2_scalar_col_test:
	cmpq	%r15, %rdx
	jge	.Lp2_row_done

	vmovsd	(%rsi,%rdx,8), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0	/* D[i,j] *= beta */
	leaq	(%r9,%rdx,8), %rax	/* &C[0,j] */
	xorl	%ecx, %ecx		/* k = 0 */

.Lp2_scalar_k_test:
	cmpq	%r13, %rcx
	jge	.Lp2_scalar_store

	vmovsd	(%rdi,%rcx,8), %xmm1	/* tmp[i,k] */
	vmovsd	(%rax), %xmm2		/* C[k,j] */
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	addq	%r11, %rax
	incq	%rcx
	jmp	.Lp2_scalar_k_test

.Lp2_scalar_store:
	vmovsd	%xmm0, (%rsi,%rdx,8)
	incq	%rdx
	jmp	.Lp2_scalar_col_test

.Lp2_row_done:
	leaq	(%rdi,%r13,8), %rdi	/* advance tmp by nj elements */
	addq	%r11, %rsi		/* advance D by nl elements */
	incq	%rbx
	jmp	.Lp2_row_test

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
