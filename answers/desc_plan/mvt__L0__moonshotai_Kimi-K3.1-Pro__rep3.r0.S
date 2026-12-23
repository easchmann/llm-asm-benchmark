	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* n */
	movq	%rdi, %rbx
	shlq	$3, %rbx		/* row stride: 8*n bytes */
	movq	%r9, %r13		/* A */
	movq	%r8, %r14		/* y_2 */
	movq	%rdx, %r15		/* x2 */

	movq	%rdi, %r9
	andq	$-4, %r9		/* n4 = n & ~3 */

	/*
	 * x1[i] += sum_j A[i*n+j] * y_1[j]
	 * rax is the current matrix row base.
	 */
	xorl	%r10d, %r10d		/* i = 0 */
	movq	%r13, %rax

.Lx1_row:
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%r11d, %r11d		/* j = 0 */

.Lx1_vector_test:
	cmpq	%r9, %r11
	jae	.Lx1_reduce

	vmovupd	(%rax,%r11,8), %ymm1
	vmovupd	(%rcx,%r11,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %r11
	jmp	.Lx1_vector_test

.Lx1_reduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lx1_scalar_test:
	cmpq	%r12, %r11
	jae	.Lx1_store

	vmovsd	(%rax,%r11,8), %xmm1
	vmulsd	(%rcx,%r11,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%r11
	jmp	.Lx1_scalar_test

.Lx1_store:
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%r10,8)

	addq	%rbx, %rax
	incq	%r10
	cmpq	%r12, %r10
	jb	.Lx1_row

	/*
	 * x2[i] += sum_j A[j*n+i] * y_2[j]
	 * Full vector blocks compute four adjacent output elements.
	 */
	xorl	%r10d, %r10d		/* i = 0 */

.Lx2_vector_test:
	cmpq	%r9, %r10
	jae	.Lx2_scalar_test

	vmovupd	(%r15,%r10,8), %ymm0
	leaq	(%r13,%r10,8), %rax	/* &A[0*n+i] */
	xorl	%r11d, %r11d		/* j = 0 */

.Lx2_vector_inner:
	vmovupd	(%rax), %ymm1
	vbroadcastsd	(%r14,%r11,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	%rbx, %rax
	incq	%r11
	cmpq	%r12, %r11
	jb	.Lx2_vector_inner

	vmovupd	%ymm0, (%r15,%r10,8)
	addq	$4, %r10
	jmp	.Lx2_vector_test

	/* Remaining output elements are computed scalarly. */
.Lx2_scalar_test:
	cmpq	%r12, %r10
	jae	.Lmvt_done

	vmovsd	(%r15,%r10,8), %xmm0
	leaq	(%r13,%r10,8), %rax	/* &A[0*n+i] */
	xorl	%r11d, %r11d		/* j = 0 */

.Lx2_scalar_inner:
	vmovsd	(%rax), %xmm1
	vmulsd	(%r14,%r11,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	%rbx, %rax
	incq	%r11
	cmpq	%r12, %r11
	jb	.Lx2_scalar_inner

	vmovsd	%xmm0, (%r15,%r10,8)
	incq	%r10
	jmp	.Lx2_scalar_test

.Lmvt_done:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	mvt, .-mvt
	.section	.note.GNU-stack,"",@progbits
