	.text
	.globl	gemver
	.type	gemver, @function
	.p2align	4
gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* Persistent arguments and loop constants. */
	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* A */
	movq	16(%rbp), %r15		/* w */
	movq	24(%rbp), %r14		/* x */
	movq	32(%rbp), %rbx		/* y */

	movq	%r12, %r10
	shlq	$3, %r10		/* row stride = 8*n */
	movq	%r12, %r11
	andq	$-4, %r11		/* vector bound = n & ~3 */

	/*
	 * Phase 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j].
	 * XMM0 (alpha) and XMM1 (beta) remain untouched.
	 */
	movq	%r13, %rsi		/* current A row */
	xorl	%edi, %edi		/* i = 0 */

.Lphase1_row:
	vbroadcastsd	(%rdx,%rdi,8), %ymm2	/* u1[i] */
	vbroadcastsd	(%r8,%rdi,8), %ymm3	/* u2[i] */
	xorl	%eax, %eax		/* j = 0 */

.Lphase1_vector:
	cmpq	%r11, %rax
	jae	.Lphase1_tail

	vmovupd	(%rcx,%rax,8), %ymm4
	vmovupd	(%r9,%rax,8), %ymm5
	vmovupd	(%rsi,%rax,8), %ymm6

	vmulpd	%ymm4, %ymm2, %ymm4
	vmulpd	%ymm5, %ymm3, %ymm5
	vaddpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm5, %ymm6, %ymm6

	vmovupd	%ymm6, (%rsi,%rax,8)
	addq	$4, %rax
	jmp	.Lphase1_vector

.Lphase1_tail:
	cmpq	%r12, %rax
	jae	.Lphase1_row_done

	vmovsd	(%rcx,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vmovsd	(%r9,%rax,8), %xmm5
	vmulsd	%xmm3, %xmm5, %xmm5
	vmovsd	(%rsi,%rax,8), %xmm6
	vaddsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm5, %xmm6, %xmm6
	vmovsd	%xmm6, (%rsi,%rax,8)

	incq	%rax
	jmp	.Lphase1_tail

.Lphase1_row_done:
	addq	%r10, %rsi
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lphase1_row

	/* Phase 2a: x[j] += z[j]. */
	movq	40(%rbp), %rdx		/* z; u1 is no longer needed */
	xorl	%eax, %eax

.Ladd_z_vector:
	cmpq	%r11, %rax
	jae	.Ladd_z_tail

	vmovupd	(%r14,%rax,8), %ymm2
	vaddpd	(%rdx,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r14,%rax,8)

	addq	$4, %rax
	jmp	.Ladd_z_vector

.Ladd_z_tail:
	cmpq	%r12, %rax
	jae	.Lphase2_rows_init

	vmovsd	(%r14,%rax,8), %xmm2
	vaddsd	(%rdx,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r14,%rax,8)

	incq	%rax
	jmp	.Ladd_z_tail

	/*
	 * Phase 2b: for each row i, add beta*y[i]*A[i,j] to x[j].
	 * Accumulating by rows keeps all A accesses contiguous.
	 */
.Lphase2_rows_init:
	movq	%r13, %rsi
	xorl	%edi, %edi

.Lphase2_row:
	vmovsd	(%rbx,%rdi,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2	/* s = beta*y[i] */
	vbroadcastsd	%xmm2, %ymm3
	xorl	%eax, %eax

.Lphase2_vector:
	cmpq	%r11, %rax
	jae	.Lphase2_tail

	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	(%r14,%rax,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)

	addq	$4, %rax
	jmp	.Lphase2_vector

.Lphase2_tail:
	cmpq	%r12, %rax
	jae	.Lphase2_row_done

	vmovsd	(%rsi,%rax,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm4
	vaddsd	(%r14,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)

	incq	%rax
	jmp	.Lphase2_tail

.Lphase2_row_done:
	addq	%r10, %rsi
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lphase2_row

	/* Phase 3: w[i] += alpha * dot(A[i,:], x). */
	movq	%r13, %rsi
	xorl	%edi, %edi

.Lphase3_row:
	vxorpd	%ymm2, %ymm2, %ymm2	/* vector accumulator */
	xorl	%eax, %eax

.Lphase3_vector:
	cmpq	%r11, %rax
	jae	.Lphase3_reduce

	vmovupd	(%rsi,%rax,8), %ymm3
	vmulpd	(%r14,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	addq	$4, %rax
	jmp	.Lphase3_vector

.Lphase3_reduce:
	vextractf128	$1, %ymm2, %xmm3
	vaddpd	%xmm3, %xmm2, %xmm2
	vpermilpd	$1, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

.Lphase3_tail:
	cmpq	%r12, %rax
	jae	.Lphase3_store

	vmovsd	(%rsi,%rax,8), %xmm3
	vmulsd	(%r14,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	incq	%rax
	jmp	.Lphase3_tail

.Lphase3_store:
	vmovsd	(%r15,%rdi,8), %xmm3
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r15,%rdi,8)

	addq	%r10, %rsi
	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lphase3_row

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
