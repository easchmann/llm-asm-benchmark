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

	movq	%rsi, %r12		/* n */
	movq	%rdi, %r13		/* m */
	movq	%rcx, %r14		/* x */
	movq	%r8,  %r15		/* y */
	movq	%r9,  %rbp		/* tmp */
	movq	%rdx, %rbx		/* current row of A */

	movq	%r12, %r11
	andq	$-4, %r11		/* n4 = n & ~3 */

	/* Initialize y to zero. */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Linit_y_vector:
	cmpq	%r11, %rax
	jge	.Linit_y_scalar
	vmovupd	%ymm0, (%r15,%rax,8)
	addq	$4, %rax
	jmp	.Linit_y_vector

.Linit_y_scalar:
	cmpq	%r12, %rax
	jge	.Linit_y_done
	vmovsd	%xmm0, (%r15,%rax,8)
	incq	%rax
	jmp	.Linit_y_scalar

.Linit_y_done:
	xorl	%r10d, %r10d		/* i = 0 */

.Lrow_loop:
	cmpq	%r13, %r10
	jge	.Ldone

	/* First pass: tmp[i] = dot(A[i,:], x). */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		/* j = 0 */

.Ldot_vector:
	cmpq	%r11, %rax
	jge	.Ldot_reduce
	vmovupd	(%rbx,%rax,8), %ymm1
	vmovupd	(%r14,%rax,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.Ldot_vector

.Ldot_reduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Ldot_scalar:
	cmpq	%r12, %rax
	jge	.Ldot_done
	vmovsd	(%rbx,%rax,8), %xmm1
	vmulsd	(%r14,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Ldot_scalar

.Ldot_done:
	vmovsd	%xmm0, (%rbp,%r10,8)

	/* Second pass: y += A[i,:] * tmp[i]. */
	vbroadcastsd	(%rbp,%r10,8), %ymm3
	xorl	%eax, %eax		/* j = 0 */

.Lupdate_y_vector:
	cmpq	%r11, %rax
	jge	.Lupdate_y_scalar
	vmovupd	(%r15,%rax,8), %ymm2
	vmovupd	(%rbx,%rax,8), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r15,%rax,8)
	addq	$4, %rax
	jmp	.Lupdate_y_vector

.Lupdate_y_scalar:
	cmpq	%r12, %rax
	jge	.Lrow_done
	vmovsd	(%r15,%rax,8), %xmm2
	vmovsd	(%rbx,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r15,%rax,8)
	incq	%rax
	jmp	.Lupdate_y_scalar

.Lrow_done:
	leaq	(%rbx,%r12,8), %rbx	/* advance by n doubles */
	incq	%r10
	jmp	.Lrow_loop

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
