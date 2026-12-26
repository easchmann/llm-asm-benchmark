	.text
	.globl	bicg
	.type	bicg, @function
bicg:
	/* Load the seventh argument before modifying the stack pointer. */
	movq	8(%rsp), %r11		/* r11 = r */

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* r12 = m */
	movq	%rsi, %r13		/* r13 = n */
	movq	%rdx, %r14		/* r14 = A */
	movq	%rcx, %r15		/* r15 = s */
	movq	%r8,  %rbx		/* rbx = q */
	movq	%r9,  %rbp		/* rbp = p */

	leaq	0(,%rdi,8), %rdi	/* rdi = row stride = 8*m */
	movq	%r12, %rdx
	andq	$-4, %rdx		/* rdx = m4 = m & ~3 */

	/* Zero s. */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax		/* j = 0 */

.Lzero_vector:
	cmpq	%rdx, %rax
	jge	.Lzero_scalar
	vmovupd	%ymm0, (%r15,%rax,8)
	addq	$4, %rax
	jmp	.Lzero_vector

.Lzero_scalar:
	cmpq	%r12, %rax
	jge	.Lzero_done
	vmovsd	%xmm0, (%r15,%rax,8)
	incq	%rax
	jmp	.Lzero_scalar

.Lzero_done:
	xorl	%esi, %esi		/* i = 0 */
	movq	%r14, %r10		/* r10 = current A row */

.Lrow_test:
	cmpq	%r13, %rsi
	jge	.Ldone

	vxorpd	%ymm0, %ymm0, %ymm0	/* q dot-product accumulator */
	vbroadcastsd (%r11,%rsi,8), %ymm4	/* r[i] in all lanes */
	xorl	%eax, %eax		/* j = 0 */

.Lcolumn_vector:
	cmpq	%rdx, %rax
	jge	.Lreduce_q

	vmovupd	(%r10,%rax,8), %ymm1	/* Four A values */
	vmovupd	(%rbp,%rax,8), %ymm2	/* Four p values */
	vmulpd	%ymm2, %ymm1, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0	/* Accumulate A*p for q[i] */

	vmovupd	(%r15,%rax,8), %ymm3	/* Current s values */
	vmulpd	%ymm4, %ymm1, %ymm1	/* A values * r[i] */
	vaddpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm3, (%r15,%rax,8)

	addq	$4, %rax
	jmp	.Lcolumn_vector

.Lreduce_q:
	/* Sum the four q accumulator lanes into the low lane of xmm0. */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lcolumn_scalar:
	cmpq	%r12, %rax
	jge	.Lfinish_row

	vmovsd	(%r10,%rax,8), %xmm1	/* A[i,j] */
	vmulsd	(%rbp,%rax,8), %xmm1, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0	/* q sum += A[i,j] * p[j] */

	vmulsd	%xmm4, %xmm1, %xmm1	/* A[i,j] * r[i] */
	vmovsd	(%r15,%rax,8), %xmm3
	vaddsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%r15,%rax,8)

	incq	%rax
	jmp	.Lcolumn_scalar

.Lfinish_row:
	vmovsd	%xmm0, (%rbx,%rsi,8)	/* q[i] */
	incq	%rsi
	addq	%rdi, %r10		/* Advance to the next A row */
	jmp	.Lrow_test

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	bicg, .-bicg

	.section .note.GNU-stack,"",@progbits
