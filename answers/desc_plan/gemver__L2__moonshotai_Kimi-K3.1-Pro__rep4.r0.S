	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$16, %rsp

	/* Preserve alpha and beta while XMM0/XMM1 are used as temporaries. */
	vmovsd	%xmm0, -48(%rbp)
	vmovsd	%xmm1, -56(%rbp)

	movq	%rdi, %r12		/* n */
	movq	%rsi, %rbx		/* A base */
	movq	24(%rbp), %r13		/* x */
	movq	16(%rbp), %r14		/* w */
	movq	32(%rbp), %r15		/* y */
	leaq	0(,%rdi,8), %r11	/* rowBytes = 8*n */
	movq	%r12, %r10
	andq	$-4, %r10		/* n4 = n rounded down to a multiple of 4 */

	/*
	 * Step 1: A = A + u1*v1^T + u2*v2^T.
	 * RSI is the current A row, RDX/R8 advance through u1/u2.
	 */
	movq	%r12, %rdi
.Lstep1_row:
	vbroadcastsd	(%rdx), %ymm0
	vbroadcastsd	(%r8), %ymm1
	xorl	%eax, %eax

.Lstep1_vector:
	cmpq	%r10, %rax
	jge	.Lstep1_scalar

	vmovupd	(%rcx,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vmovupd	(%r9,%rax,8), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3
	vmovupd	(%rsi,%rax,8), %ymm4
	vaddpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%rsi,%rax,8)

	addq	$4, %rax
	jmp	.Lstep1_vector

.Lstep1_scalar:
	cmpq	%r12, %rax
	jge	.Lstep1_row_done

	vmovsd	(%rcx,%rax,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	(%r9,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	(%rsi,%rax,8), %xmm4
	vaddsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rsi,%rax,8)

	incq	%rax
	jmp	.Lstep1_scalar

.Lstep1_row_done:
	addq	%r11, %rsi
	addq	$8, %rdx
	addq	$8, %r8
	decq	%rdi
	jne	.Lstep1_row

	/*
	 * Step 2, first part:
	 * accumulate beta*A^T*y directly into the existing x.
	 */
	vbroadcastsd	-56(%rbp), %ymm15
	movq	%rbx, %rsi
	movq	%r12, %rdi

.Lstep2_row:
	vbroadcastsd	(%r15), %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0	/* beta*y[i], also in low scalar lane */
	xorl	%eax, %eax

.Lstep2_vector:
	cmpq	%r10, %rax
	jge	.Lstep2_scalar

	vmovupd	(%rsi,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r13,%rax,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%rax,8)

	addq	$4, %rax
	jmp	.Lstep2_vector

.Lstep2_scalar:
	cmpq	%r12, %rax
	jge	.Lstep2_row_done

	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r13,%rax,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%rax,8)

	incq	%rax
	jmp	.Lstep2_scalar

.Lstep2_row_done:
	addq	%r11, %rsi
	addq	$8, %r15
	decq	%rdi
	jne	.Lstep2_row

	/* Step 2, second part: x = x + z. */
	movq	40(%rbp), %rdx		/* z */
	xorl	%eax, %eax

.Lstep2_z_vector:
	cmpq	%r10, %rax
	jge	.Lstep2_z_scalar

	vmovupd	(%r13,%rax,8), %ymm0
	vaddpd	(%rdx,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r13,%rax,8)

	addq	$4, %rax
	jmp	.Lstep2_z_vector

.Lstep2_z_scalar:
	cmpq	%r12, %rax
	jge	.Lstep3_init

	vmovsd	(%r13,%rax,8), %xmm0
	vaddsd	(%rdx,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r13,%rax,8)

	incq	%rax
	jmp	.Lstep2_z_scalar

	/* Step 3: w = w + alpha*A*x. */
.Lstep3_init:
	vbroadcastsd	-48(%rbp), %ymm15
	movq	%rbx, %rsi
	movq	%r12, %rdi

.Lstep3_row:
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax

.Lstep3_vector:
	cmpq	%r10, %rax
	jge	.Lstep3_reduce

	vmovupd	(%rsi,%rax,8), %ymm1
	vmulpd	(%r13,%rax,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %rax
	jmp	.Lstep3_vector

.Lstep3_reduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Lstep3_scalar:
	cmpq	%r12, %rax
	jge	.Lstep3_row_done

	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	(%r13,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%rax
	jmp	.Lstep3_scalar

.Lstep3_row_done:
	vmulsd	%xmm15, %xmm0, %xmm0
	vaddsd	(%r14), %xmm0, %xmm0
	vmovsd	%xmm0, (%r14)

	addq	$8, %r14
	addq	%r11, %rsi
	decq	%rdi
	jne	.Lstep3_row

	vzeroupper
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
