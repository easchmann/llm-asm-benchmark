	.text
	.globl	trmm
	.type	trmm, @function

/*
 * B = alpha * A^T * B, where A is unit lower triangular.
 *
 * For each row i:
 *   B(i,:) = alpha * (B(i,:) +
 *                     sum_{k=i+1}^{m-1} A(k,i) * B(k,:))
 *
 * Rows are processed in increasing order of i.  Consequently, every
 * B(k,:) used to form row i is still an unmodified input row.
 *
 * Register usage after the prologue:
 *   r12 = m                 r13 = n
 *   r14 = A                 r15 = B
 *   rbx = 8*m (A row stride in bytes)
 *   rbp = 8*n (B row stride in bytes)
 *   rdi = i                 rsi = current byte offset within B rows
 *   rdx = B(i,0)            r9  = m-i-1
 *   r10 = &A(i+1,i)         r11 = &B(i+1,0)
 *   ymm15 = four copies of alpha
 */
trmm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12
	movq	%rsi, %r13
	movq	%rdx, %r14
	movq	%rcx, %r15

	movq	%r12, %rbx
	salq	$3, %rbx
	movq	%r13, %rbp
	salq	$3, %rbp

	vbroadcastsd	%xmm0, %ymm15

	xorl	%edi, %edi

.Lrow_test:
	cmpq	%r12, %rdi
	jae	.Ldone

	/* rdx = &B(i,0) */
	movq	%rdi, %rax
	imulq	%rbp, %rax
	leaq	(%r15,%rax), %rdx

	/* r10 = &A(i+1,i), r11 = &B(i+1,0) */
	leaq	1(%rdi), %rcx
	movq	%rcx, %rax
	imulq	%rbx, %rax
	leaq	(%r14,%rax), %r10
	leaq	(%r10,%rdi,8), %r10

	movq	%rcx, %rax
	imulq	%rbp, %rax
	leaq	(%r15,%rax), %r11

	/* Number of terms below the diagonal in this column of A. */
	movq	%r12, %r9
	subq	%rdi, %r9
	decq	%r9

	xorl	%esi, %esi

	/* Process 16 columns at a time. */
.Lvec16_check:
	movq	%rbp, %rax
	subq	%rsi, %rax
	cmpq	$128, %rax
	jb	.Lvec4_check

	vmovupd	 0(%rdx,%rsi), %ymm0
	vmovupd	32(%rdx,%rsi), %ymm1
	vmovupd	64(%rdx,%rsi), %ymm2
	vmovupd	96(%rdx,%rsi), %ymm3

	movq	%r10, %rax
	leaq	(%r11,%rsi), %r8
	movq	%r9, %rcx
	testq	%rcx, %rcx
	je	.Lvec16_scale

.Lvec16_kloop:
	vbroadcastsd	(%rax), %ymm4

	vmulpd	 0(%r8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	32(%r8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmulpd	64(%r8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmulpd	96(%r8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	%rbx, %rax
	addq	%rbp, %r8
	decq	%rcx
	jne	.Lvec16_kloop

.Lvec16_scale:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm3, %ymm3

	vmovupd	%ymm0,  0(%rdx,%rsi)
	vmovupd	%ymm1, 32(%rdx,%rsi)
	vmovupd	%ymm2, 64(%rdx,%rsi)
	vmovupd	%ymm3, 96(%rdx,%rsi)

	addq	$128, %rsi
	jmp	.Lvec16_check

	/* Process four columns at a time. */
.Lvec4_check:
	movq	%rbp, %rax
	subq	%rsi, %rax
	cmpq	$32, %rax
	jb	.Lscalar_columns

	vmovupd	(%rdx,%rsi), %ymm0

	movq	%r10, %rax
	leaq	(%r11,%rsi), %r8
	movq	%r9, %rcx
	testq	%rcx, %rcx
	je	.Lvec4_scale

.Lvec4_kloop:
	vbroadcastsd	(%rax), %ymm4
	vmulpd	(%r8), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0

	addq	%rbx, %rax
	addq	%rbp, %r8
	decq	%rcx
	jne	.Lvec4_kloop

.Lvec4_scale:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rsi)

	addq	$32, %rsi
	jmp	.Lvec4_check

	/* Handle the final zero to three columns scalarly. */
.Lscalar_columns:
	cmpq	%rbp, %rsi
	jae	.Lrow_done

	vmovsd	(%rdx,%rsi), %xmm0

	movq	%r10, %rax
	leaq	(%r11,%rsi), %r8
	movq	%r9, %rcx
	testq	%rcx, %rcx
	je	.Lscalar_scale

.Lscalar_kloop:
	vmovsd	(%rax), %xmm1
	vmulsd	(%r8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	%rbx, %rax
	addq	%rbp, %r8
	decq	%rcx
	jne	.Lscalar_kloop

.Lscalar_scale:
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rsi)

	addq	$8, %rsi
	jmp	.Lscalar_columns

.Lrow_done:
	incq	%rdi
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

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
