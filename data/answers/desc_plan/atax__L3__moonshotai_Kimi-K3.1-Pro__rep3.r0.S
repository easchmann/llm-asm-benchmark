	.text
	.globl	atax
	.type	atax, @function
atax:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Preserve the arguments in callee-saved registers. */
	movq	%rdi, %r12		/* r12 = m */
	movq	%rsi, %r13		/* r13 = n */
	movq	%rdx, %r14		/* r14 = A */
	movq	%rcx, %r15		/* r15 = x */
	movq	%r8,  %rbx		/* rbx = y */
	movq	%r9,  %rbp		/* rbp = tmp */

	salq	$3, %rsi		/* rsi = row stride in bytes */
	movq	%r13, %r10
	andq	$-4, %r10		/* r10 = n rounded down to a multiple of 4 */

	/* Phase 1: tmp[i] = dot(A[i,*], x). */
	movq	%r14, %r11		/* current A row */
	movq	%rbp, %rdx		/* current tmp element */
	xorl	%ecx, %ecx		/* i = 0 */

	.p2align 4
.Ltmp_row:
	xorl	%eax, %eax		/* j = 0 */
	vxorpd	%ymm0, %ymm0, %ymm0

.Ltmp_vector_test:
	cmpq	%r10, %rax
	jae	.Ltmp_reduce
	vmovupd	(%r11,%rax,8), %ymm1
	vmovupd	(%r15,%rax,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Ltmp_vector_test

.Ltmp_reduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Ltmp_tail_test:
	cmpq	%r13, %rax
	jae	.Ltmp_store
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	(%r15,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Ltmp_tail_test

.Ltmp_store:
	vmovsd	%xmm0, (%rdx)
	addq	%rsi, %r11
	addq	$8, %rdx
	incq	%rcx
	cmpq	%r12, %rcx
	jb	.Ltmp_row

	/* Phase 2, row 0: initialize y without reading its old contents. */
	movq	%r14, %r11
	vbroadcastsd	(%rbp), %ymm0
	xorl	%eax, %eax

.Ly_init_vector_test:
	cmpq	%r10, %rax
	jae	.Ly_init_tail_test
	vmovupd	(%r11,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rbx,%rax,8)
	addq	$4, %rax
	jmp	.Ly_init_vector_test

.Ly_init_tail_test:
	cmpq	%r13, %rax
	jae	.Lremaining_rows_setup
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rbx,%rax,8)
	incq	%rax
	jmp	.Ly_init_tail_test

	/* Accumulate rows 1 through m-1 into y. */
.Lremaining_rows_setup:
	movl	$1, %ecx		/* i = 1 */
	leaq	(%r14,%rsi), %r11
	leaq	8(%rbp), %rdx
	cmpq	%r12, %rcx
	jae	.Ldone

	.p2align 4
.Ly_row:
	vbroadcastsd	(%rdx), %ymm0
	xorl	%eax, %eax

.Ly_vector_test:
	cmpq	%r10, %rax
	jae	.Ly_tail_test
	vmovupd	(%r11,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rbx,%rax,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rbx,%rax,8)
	addq	$4, %rax
	jmp	.Ly_vector_test

.Ly_tail_test:
	cmpq	%r13, %rax
	jae	.Ly_next_row
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rbx,%rax,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rbx,%rax,8)
	incq	%rax
	jmp	.Ly_tail_test

.Ly_next_row:
	addq	%rsi, %r11
	addq	$8, %rdx
	incq	%rcx
	cmpq	%r12, %rcx
	jb	.Ly_row

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
