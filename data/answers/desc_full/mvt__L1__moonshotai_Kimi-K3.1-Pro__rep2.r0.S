	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%rbx

	/* r10 = largest multiple of four not exceeding n. */
	movq	%rdi, %r10
	andq	$-4, %r10

	/*
	 * x1[i] += dot(A[i, 0:n], y_1[0:n])
	 * r11 points to the current row of A, and rbx is the row index.
	 */
	movq	%r9, %r11
	xorl	%ebx, %ebx

.Lx1_row:
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax

.Lx1_vector_loop:
	cmpq	%r10, %rax
	jae	.Lx1_reduce

	vmovupd	(%r11,%rax,8), %ymm2
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	addq	$4, %rax
	jmp	.Lx1_vector_loop

.Lx1_reduce:
	/* Reduce the four vector lanes to the low lane of xmm0. */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vpermilpd	$1, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lx1_tail:
	cmpq	%rdi, %rax
	jae	.Lx1_store

	vmovsd	(%r11,%rax,8), %xmm2
	vmulsd	(%rcx,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	incq	%rax
	jmp	.Lx1_tail

.Lx1_store:
	vaddsd	(%rsi,%rbx,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%rbx,8)

	incq	%rbx
	leaq	(%r11,%rdi,8), %r11
	cmpq	%rdi, %rbx
	jb	.Lx1_row

	/*
	 * Compute x2 four columns at a time. Each vector lane accumulates
	 * one column dot product while r11 walks down the rows of A.
	 */
	xorl	%ebx, %ebx

.Lx2_vector_columns:
	cmpq	%r10, %rbx
	jae	.Lx2_scalar_columns

	vxorpd	%ymm0, %ymm0, %ymm0
	leaq	(%r9,%rbx,8), %r11
	xorl	%eax, %eax

.Lx2_vector_rows:
	vmovupd	(%r11), %ymm2
	vbroadcastsd	(%r8,%rax,8), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	leaq	(%r11,%rdi,8), %r11
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lx2_vector_rows

	vmovupd	(%rdx,%rbx,8), %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rbx,8)

	addq	$4, %rbx
	jmp	.Lx2_vector_columns

	/* Handle the remaining one to three columns. */
.Lx2_scalar_columns:
	cmpq	%rdi, %rbx
	jae	.Ldone

	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%r9,%rbx,8), %r11
	xorl	%eax, %eax

.Lx2_scalar_rows:
	vmovsd	(%r11), %xmm2
	vmulsd	(%r8,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0

	leaq	(%r11,%rdi,8), %r11
	incq	%rax
	cmpq	%rdi, %rax
	jb	.Lx2_scalar_rows

	vaddsd	(%rdx,%rbx,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rbx,8)

	incq	%rbx
	jmp	.Lx2_scalar_columns

.Ldone:
	vzeroupper
	popq	%rbx
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
