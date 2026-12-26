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

	movq	%rdi, %r12		/* r12 = m */
	movq	%rsi, %r13		/* r13 = n */
	vbroadcastsd	%xmm0, %ymm15	/* alpha in all four lanes */

	movq	%r12, %rbx
	shlq	$3, %rbx		/* rbx = A row stride = 8*m */
	movq	%r13, %rbp
	shlq	$3, %rbp		/* rbp = B row stride = 8*n */

	leaq	(%rdx,%rbx), %r14	/* initially &A[1,0] */
	movq	%rcx, %r15		/* r15 = &B[i,0], initially i = 0 */
	xorl	%edi, %edi		/* rdi = i */

.Lrow_loop:
	movq	%r12, %rsi
	subq	%rdi, %rsi
	decq	%rsi			/* rsi = m-i-1 accumulation steps */
	movq	%r14, %r8		/* r8 = &A[i+1,i] */
	leaq	(%r15,%rbp), %r9	/* r9 = &B[i+1,0] */
	testq	%rsi, %rsi
	jz	.Lscale_row

.Lk_loop:
	vbroadcastsd	(%r8), %ymm14	/* A[k,i] */

	movq	%r15, %rdx		/* destination cursor: B[i,j] */
	movq	%r9, %rcx		/* source cursor: B[k,j] */
	movq	%r13, %rax
	shrq	$2, %rax		/* number of four-element blocks */
	jz	.Laccum_tail_count

	.p2align	4
.Laccum_vector_loop:
	vmovupd	(%rcx), %ymm0
	vmovupd	(%rdx), %ymm1
	vmulpd	%ymm14, %ymm0, %ymm0
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)
	addq	$32, %rdx
	addq	$32, %rcx
	decq	%rax
	jnz	.Laccum_vector_loop

.Laccum_tail_count:
	movq	%r13, %rax
	andq	$3, %rax
	jz	.Laccum_done

	.p2align	4
.Laccum_scalar_loop:
	vmovsd	(%rcx), %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0
	vaddsd	(%rdx), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)
	addq	$8, %rdx
	addq	$8, %rcx
	decq	%rax
	jnz	.Laccum_scalar_loop

.Laccum_done:
	addq	%rbx, %r8		/* &A[k+1,i] */
	addq	%rbp, %r9		/* &B[k+1,0] */
	decq	%rsi
	jnz	.Lk_loop

.Lscale_row:
	movq	%r15, %rdx
	movq	%r13, %rax
	shrq	$2, %rax
	jz	.Lscale_tail_count

	.p2align	4
.Lscale_vector_loop:
	vmovupd	(%rdx), %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)
	addq	$32, %rdx
	decq	%rax
	jnz	.Lscale_vector_loop

.Lscale_tail_count:
	movq	%r13, %rax
	andq	$3, %rax
	jz	.Lrow_finished

	.p2align	4
.Lscale_scalar_loop:
	vmovsd	(%rdx), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)
	addq	$8, %rdx
	decq	%rax
	jnz	.Lscale_scalar_loop

.Lrow_finished:
	addq	%rbp, %r15		/* advance to the next B row */
	leaq	8(%r14,%rbx), %r14	/* &A[i+2,i+1] for the next row */
	incq	%rdi
	cmpq	%r12, %rdi
	jne	.Lrow_loop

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
