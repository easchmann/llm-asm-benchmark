	.text
	.globl	trmm
	.type	trmm, @function

/*
 * void trmm(long m, long n, double alpha,
 *           const double *A, double *B)
 *
 * B[i,j] = alpha * (B[i,j] +
 *                   sum_{k=i+1}^{m-1} A[k,i] * B[k,j])
 *
 * Rows are processed from top to bottom.  Thus, whenever row i is
 * overwritten, all source rows k > i still contain their original values.
 *
 * Register allocation after the prologue:
 *   rbx  = number of output rows remaining
 *   rbp  = current output row of B
 *   r12  = n
 *   r13  = A row stride in bytes (8*m)
 *   r14  = B row stride in bytes (8*n)
 *   r15  = first subdiagonal A element needed for the current output row
 *   ymm15/xmm14 = broadcast/scalar alpha
 */
trmm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx
	movq	%rsi, %r12
	leaq	0(,%rdi,8), %r13
	leaq	0(,%rsi,8), %r14

	/* For row zero, the first coefficient is A[1,0]. */
	leaq	(%rdx,%r13), %r15
	movq	%rcx, %rbp

	/* Replicate alpha without requiring an AVX2 register broadcast. */
	vmovddup	%xmm0, %xmm14
	vinsertf128	$1, %xmm14, %ymm14, %ymm15

.Lrow_loop:
	/* There are (rows_remaining - 1) source rows below this row. */
	movq	%rbx, %r8
	decq	%r8
	jz	.Lscale_row

	movq	%r15, %rax		/* Current A[k,i]. */
	leaq	(%rbp,%r14), %r10	/* Current source row B[k,*]. */

.Laccumulate_k:
	vbroadcastsd	(%rax), %ymm1

	movq	%rbp, %rsi		/* Destination B[i,*]. */
	movq	%r10, %rdi		/* Source B[k,*]. */

	movq	%r12, %rcx
	shrq	$2, %rcx
	jz	.Laccumulate_tail_setup

	.p2align 4
.Laccumulate_vector:
	vmovupd	(%rdi), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	(%rsi), %ymm3, %ymm3
	vmovupd	%ymm3, (%rsi)

	addq	$32, %rsi
	addq	$32, %rdi
	decq	%rcx
	jnz	.Laccumulate_vector

.Laccumulate_tail_setup:
	movq	%r12, %rcx
	andq	$3, %rcx
	jz	.Lnext_k

	.p2align 4
.Laccumulate_tail:
	vmovsd	(%rsi), %xmm3
	vmulsd	(%rdi), %xmm1, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%rsi)

	addq	$8, %rsi
	addq	$8, %rdi
	decq	%rcx
	jnz	.Laccumulate_tail

.Lnext_k:
	addq	%r13, %rax		/* A[k+1,i] */
	addq	%r14, %r10		/* B[k+1,*] */
	decq	%r8
	jnz	.Laccumulate_k

.Lscale_row:
	movq	%rbp, %rsi
	movq	%r12, %rcx
	shrq	$2, %rcx
	jz	.Lscale_tail_setup

	.p2align 4
.Lscale_vector:
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm15, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi)

	addq	$32, %rsi
	decq	%rcx
	jnz	.Lscale_vector

.Lscale_tail_setup:
	movq	%r12, %rcx
	andq	$3, %rcx
	jz	.Lrow_finished

	.p2align 4
.Lscale_tail:
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm14, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi)

	addq	$8, %rsi
	decq	%rcx
	jnz	.Lscale_tail

.Lrow_finished:
	decq	%rbx
	jz	.Ldone

	addq	%r14, %rbp		/* Next output row of B. */

	/*
	 * Advancing from output row i to i+1 advances the first required
	 * coefficient from A[i+1,i] to A[i+2,i+1], a byte offset of 8*(m+1).
	 */
	leaq	8(%r15,%r13), %r15
	jmp	.Lrow_loop

.Ldone:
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
