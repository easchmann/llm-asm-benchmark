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

	/* Preserve arguments and frequently used pointers. */
	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* original A */
	movq	16(%rbp), %r15		/* w */
	movq	24(%rbp), %r14		/* x */
	movq	32(%rbp), %rbx		/* y */

	movq	%r12, %r10
	andq	$-4, %r10		/* n4 = n rounded down to a multiple of 4 */
	movq	%r12, %r11
	shlq	$3, %r11		/* A row stride = 8*n */

	vmovapd	%xmm0, %xmm14		/* preserve alpha */

	/* Put four copies of beta in YMM15, using AVX instructions only. */
	vmovapd	%xmm1, %xmm15
	vunpcklpd	%xmm15, %xmm15, %xmm15
	vinsertf128	$1, %xmm15, %ymm15, %ymm15

	/*
	 * Phase 1:
	 * A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	 */
	xorl	%eax, %eax		/* i = 0 */

.Lphase1_row:
	vbroadcastsd	(%rdx,%rax,8), %ymm2	/* u1[i] */
	vbroadcastsd	(%r8,%rax,8), %ymm3	/* u2[i] */

	xorl	%edi, %edi		/* j = 0 */
	cmpq	%r10, %rdi
	jae	.Lphase1_tail_test

.Lphase1_vector:
	vmovupd	(%rcx,%rdi,8), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vmovupd	(%rsi,%rdi,8), %ymm4
	vaddpd	%ymm0, %ymm4, %ymm4

	vmovupd	(%r9,%rdi,8), %ymm0
	vmulpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm4, (%rsi,%rdi,8)

	addq	$4, %rdi
	cmpq	%r10, %rdi
	jb	.Lphase1_vector

.Lphase1_tail_test:
	cmpq	%r12, %rdi
	jae	.Lphase1_next_row

.Lphase1_scalar:
	vmovsd	(%rcx,%rdi,8), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vmovsd	(%rsi,%rdi,8), %xmm4
	vaddsd	%xmm0, %xmm4, %xmm4

	vmovsd	(%r9,%rdi,8), %xmm0
	vmulsd	%xmm3, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, (%rsi,%rdi,8)

	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lphase1_scalar

.Lphase1_next_row:
	addq	%r11, %rsi
	incq	%rax
	cmpq	%r12, %rax
	jb	.Lphase1_row

	/*
	 * Phase 2:
	 * Traverse A by rows and accumulate
	 * beta*A[j][i]*y[j] into x[i].
	 */
	movq	%r13, %rsi
	xorl	%eax, %eax		/* j = 0 */

.Lphase2_row:
	vbroadcastsd	(%rbx,%rax,8), %ymm2	/* y[j] */

	xorl	%edi, %edi		/* i = 0 */
	cmpq	%r10, %rdi
	jae	.Lphase2_tail_test

.Lphase2_vector:
	vmovupd	(%rsi,%rdi,8), %ymm0
	vmulpd	%ymm2, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	(%r14,%rdi,8), %ymm4
	vaddpd	%ymm0, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rdi,8)

	addq	$4, %rdi
	cmpq	%r10, %rdi
	jb	.Lphase2_vector

.Lphase2_tail_test:
	cmpq	%r12, %rdi
	jae	.Lphase2_next_row

.Lphase2_scalar:
	vmovsd	(%rsi,%rdi,8), %xmm0
	vmulsd	%xmm2, %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	(%r14,%rdi,8), %xmm4
	vaddsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rdi,8)

	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lphase2_scalar

.Lphase2_next_row:
	addq	%r11, %rsi
	incq	%rax
	cmpq	%r12, %rax
	jb	.Lphase2_row

	/*
	 * Phase 3:
	 * x[i] += z[i]
	 */
	movq	40(%rbp), %rdx		/* z */
	xorl	%edi, %edi
	cmpq	%r10, %rdi
	jae	.Lphase3_tail_test

.Lphase3_vector:
	vmovupd	(%r14,%rdi,8), %ymm0
	vaddpd	(%rdx,%rdi,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r14,%rdi,8)

	addq	$4, %rdi
	cmpq	%r10, %rdi
	jb	.Lphase3_vector

.Lphase3_tail_test:
	cmpq	%r12, %rdi
	jae	.Lphase3_done

.Lphase3_scalar:
	vmovsd	(%r14,%rdi,8), %xmm0
	vaddsd	(%rdx,%rdi,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%rdi,8)

	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lphase3_scalar

.Lphase3_done:
	/*
	 * Phase 4:
	 * w[i] += alpha * dot(A[i][:], x)
	 */
	movq	%r13, %rsi
	xorl	%eax, %eax		/* i = 0 */

.Lphase4_row:
	vxorpd	%ymm4, %ymm4, %ymm4	/* four partial dot-product sums */

	xorl	%edi, %edi		/* j = 0 */
	cmpq	%r10, %rdi
	jae	.Lphase4_reduce

.Lphase4_vector:
	vmovupd	(%rsi,%rdi,8), %ymm0
	vmulpd	(%r14,%rdi,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm4, %ymm4

	addq	$4, %rdi
	cmpq	%r10, %rdi
	jb	.Lphase4_vector

.Lphase4_reduce:
	/* Add high and low 128-bit halves, then the two remaining lanes. */
	vextractf128	$1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4
	vunpckhpd	%xmm4, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm5	/* XMM5 = vector partial sum */

	cmpq	%r12, %rdi
	jae	.Lphase4_update_w

.Lphase4_scalar:
	vmovsd	(%rsi,%rdi,8), %xmm0
	vmulsd	(%r14,%rdi,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm5, %xmm5

	incq	%rdi
	cmpq	%r12, %rdi
	jb	.Lphase4_scalar

.Lphase4_update_w:
	vmulsd	%xmm14, %xmm5, %xmm0
	vaddsd	(%r15,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%rax,8)

	addq	%r11, %rsi
	incq	%rax
	cmpq	%r12, %rax
	jb	.Lphase4_row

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
