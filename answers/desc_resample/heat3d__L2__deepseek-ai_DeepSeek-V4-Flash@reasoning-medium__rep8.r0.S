/* heat3d.S - GNU assembler, AT&T syntax, x86-64, System V ABI */
	.section .text
	.globl heat3d

/* void heat3d(long tsteps, long n, double *A, double *B)
   rdi = tsteps, rsi = n, rdx = A, rcx = B */
heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r13		/* tsteps */
	movq	%rsi, %r11		/* n */
	movq	%rdx, %r14		/* A */
	movq	%rcx, %r15		/* B */

	/* r12 = n*n */
	movq	%r11, %r12
	imulq	%r11, %r12

	/* rbx = n-2 */
	movq	%r11, %rbx
	subq	$2, %rbx

	xorq	%rbp, %rbp		/* step counter */
.Lstep_loop:
	cmpq	%r13, %rbp
	jge	.Ldone

	/* --------------------------- one pass: B = stencil(A) --------------------------- */
	movq	$1, %r8			/* i = 1 */
.L_i_loop1:
	cmpq	%rbx, %r8
	jg	.L_end_i_loop1

	/* j loop over interior */
	movq	$1, %r9			/* j = 1 */
.L_j_loop1:
	cmpq	%rbx, %r9
	jg	.L_end_j_loop1

	/* compute base = i*n*n + j*n  (stored in rcx) */
	movq	%r8, %rdi
	imulq	%r12, %rdi		/* i*n*n */
	movq	%r9, %rsi
	imulq	%r11, %rsi		/* j*n */
	addq	%rsi, %rdi
	movq	%rdi, %rcx		/* rcx = base */

	/* k loop */
	movq	$1, %r10		/* k = 1 */
.L_k_loop1:
	cmpq	%rbx, %r10
	jg	.L_end_k_loop1

	/* offset = base + k  stored in rsi */
	movq	%rcx, %rsi
	addq	%r10, %rsi

	/* load A[offset] and six neighbours into xmm0-xmm6 */
	movq	%r14, %rax
	addq	%rsi, %rax		/* rax = &A[offset] */
	movsd	(%rax), %xmm0		/* A[offset] */
	movsd	-8(%rax), %xmm1		/* A[offset-1] */
	movsd	8(%rax), %xmm2		/* A[offset+1] */

	movq	%r11, %rdi		/* rdi = n */
	movq	%rax, %rdx
	subq	%rdi, %rdx
	movsd	(%rdx), %xmm3		/* A[offset-n] */
	leaq	(%rax,%rdi), %rdx
	movsd	(%rdx), %xmm4		/* A[offset+n] */

	movq	%r12, %rdi		/* rdi = n*n */
	movq	%rax, %rdx
	subq	%rdi, %rdx
	movsd	(%rdx), %xmm5		/* A[offset-n*n] */
	leaq	(%rax,%rdi), %rdx
	movsd	(%rdx), %xmm6		/* A[offset+n*n] */

	/* sum the six neighbours */
	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	addsd	%xmm4, %xmm1
	addsd	%xmm5, %xmm1
	addsd	%xmm6, %xmm1		/* xmm1 = sum_neighbours */

	/* B[offset] = 0.25*A[offset] + 0.125*sum */
	movsd	.LC0(%rip), %xmm7
	movsd	.LC1(%rip), %xmm8
	mulsd	%xmm7, %xmm0		/* 0.25*A[offset] */
	mulsd	%xmm8, %xmm1		/* 0.125*sum */
	addsd	%xmm1, %xmm0		/* result */

	movq	%r15, %rax
	addq	%rsi, %rax		/* rax = &B[offset] */
	movsd	%xmm0, (%rax)

	incq	%r10
	jmp	.L_k_loop1
.L_end_k_loop1:

	incq	%r9
	jmp	.L_j_loop1
.L_end_j_loop1:

	incq	%r8
	jmp	.L_i_loop1
.L_end_i_loop1:

	/* --------------------------- one pass: A = stencil(B) --------------------------- */
	movq	$1, %r8			/* i = 1 */
.L_i_loop2:
	cmpq	%rbx, %r8
	jg	.L_end_i_loop2

	movq	$1, %r9			/* j = 1 */
.L_j_loop2:
	cmpq	%rbx, %r9
	jg	.L_end_j_loop2

	/* compute base = i*n*n + j*n */
	movq	%r8, %rdi
	imulq	%r12, %rdi
	movq	%r9, %rsi
	imulq	%r11, %rsi
	addq	%rsi, %rdi
	movq	%rdi, %rcx

	movq	$1, %r10		/* k = 1 */
.L_k_loop2:
	cmpq	%rbx, %r10
	jg	.L_end_k_loop2

	movq	%rcx, %rsi
	addq	%r10, %rsi

	/* load B[offset] and neighbours */
	movq	%r15, %rax
	addq	%rsi, %rax		/* &B[offset] */
	movsd	(%rax), %xmm0
	movsd	-8(%rax), %xmm1
	movsd	8(%rax), %xmm2

	movq	%r11, %rdi
	movq	%rax, %rdx
	subq	%rdi, %rdx
	movsd	(%rdx), %xmm3
	leaq	(%rax,%rdi), %rdx
	movsd	(%rdx), %xmm4

	movq	%r12, %rdi
	movq	%rax, %rdx
	subq	%rdi, %rdx
	movsd	(%rdx), %xmm5
	leaq	(%rax,%rdi), %rdx
	movsd	(%rdx), %xmm6

	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	addsd	%xmm4, %xmm1
	addsd	%xmm5, %xmm1
	addsd	%xmm6, %xmm1

	movsd	.LC0(%rip), %xmm7
	movsd	.LC1(%rip), %xmm8
	mulsd	%xmm7, %xmm0
	mulsd	%xmm8, %xmm1
	addsd	%xmm1, %xmm0

	/* store to A[offset] */
	movq	%r14, %rax
	addq	%rsi, %rax
	movsd	%xmm0, (%rax)

	incq	%r10
	jmp	.L_k_loop2
.L_end_k_loop2:

	incq	%r9
	jmp	.L_j_loop2
.L_end_j_loop2:

	incq	%r8
	jmp	.L_i_loop2
.L_end_i_loop2:

	/* next step */
	incq	%rbp
	jmp	.Lstep_loop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .rodata
.LC0:	.double 0.25
.LC1:	.double 0.125

	.section .note.GNU-stack,"",@progbits
