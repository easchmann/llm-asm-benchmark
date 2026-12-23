	.text
	.globl	atax
	.type	atax, @function
	.p2align	4
atax:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* m */
	movq	%rsi, %r13		/* n */
	movq	%rdx, %r14		/* current A row */
	movq	%rcx, %r15		/* x */
	movq	%r8,  %rbx		/* y */
	movq	%r9,  %rbp		/* tmp */

	movq	%r13, %rsi
	shlq	$3, %rsi		/* row stride: 8*n bytes */

	movq	%r13, %rdx
	andq	$-4, %rdx		/* nv = n rounded down to a multiple of 4 */

	/* Initialize every element of y to zero. */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%rcx, %rcx

.Linit_vector:
	cmpq	%rdx, %rcx
	jge	.Linit_tail_test
	vmovupd	%ymm0, (%rbx,%rcx,8)
	addq	$4, %rcx
	jmp	.Linit_vector

.Linit_tail_test:
	cmpq	%r13, %rcx
	jge	.Linit_done
	vmovsd	%xmm0, (%rbx,%rcx,8)
	incq	%rcx
	jmp	.Linit_tail_test

.Linit_done:
	xorq	%rdi, %rdi		/* i = 0 */

.Lrow_loop:
	/* Compute tmp[i] = dot(A[i,:], x). */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%rcx, %rcx

.Ldot_vector:
	cmpq	%rdx, %rcx
	jge	.Ldot_reduce
	vmovupd	(%r14,%rcx,8), %ymm1
	vmovupd	(%r15,%rcx,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rcx
	jmp	.Ldot_vector

.Ldot_reduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	movq	%rdx, %rcx
.Ldot_tail:
	cmpq	%r13, %rcx
	jge	.Ldot_done
	vmovsd	(%r14,%rcx,8), %xmm1
	vmulsd	(%r15,%rcx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	jmp	.Ldot_tail

.Ldot_done:
	vmovsd	%xmm0, (%rbp,%rdi,8)
	vbroadcastsd	(%rbp,%rdi,8), %ymm3

	/* Update y[j] += A[i][j] * tmp[i]. */
	xorq	%rcx, %rcx
.Lupdate_vector:
	cmpq	%rdx, %rcx
	jge	.Lupdate_tail_start
	vmovupd	(%r14,%rcx,8), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vmovupd	(%rbx,%rcx,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rbx,%rcx,8)
	addq	$4, %rcx
	jmp	.Lupdate_vector

.Lupdate_tail_start:
	movq	%rdx, %rcx
.Lupdate_tail:
	cmpq	%r13, %rcx
	jge	.Lrow_done
	vmovsd	(%r14,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rbx,%rcx,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%rbx,%rcx,8)
	incq	%rcx
	jmp	.Lupdate_tail

.Lrow_done:
	incq	%rdi
	addq	%rsi, %r14
	cmpq	%r12, %rdi
	jl	.Lrow_loop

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
