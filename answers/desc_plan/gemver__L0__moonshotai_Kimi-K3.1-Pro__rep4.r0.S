	.text
	.globl	gemver
	.type	gemver, @function
	.p2align	4
gemver:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx		/* n */
	movq	%rsi, %r12		/* original A base */
	movq	56(%rsp), %r14		/* w */
	movq	64(%rsp), %r13		/* x */
	movq	72(%rsp), %r15		/* y */
	movq	80(%rsp), %rbp		/* z */

	shlq	$3, %rdi		/* row stride = 8*n */
	movq	%rbx, %rax
	andq	$-4, %rax		/* nv = n rounded down to a multiple of 4 */

	vmovapd	%xmm0, %xmm14		/* preserve alpha */

	/* Set all four lanes of YMM15 to beta, retaining beta in its low lane. */
	vmovddup	%xmm1, %xmm15
	vinsertf128	$1, %xmm15, %ymm15, %ymm15

	/*
	 * Stage 1:
	 * A[i,j] = A[i,j] + u1[i]*v1[j] + u2[i]*v2[j].
	 */
	movq	%r12, %rsi		/* current A row */
	xorl	%r10d, %r10d		/* i = 0 */

.Lgemver_stage1_row:
	vbroadcastsd	(%rdx,%r10,8), %ymm0	/* u1[i] */
	vbroadcastsd	(%r8,%r10,8), %ymm1	/* u2[i] */
	xorl	%r11d, %r11d			/* j = 0 */

.Lgemver_stage1_vector_test:
	cmpq	%rax, %r11
	jge	.Lgemver_stage1_tail_test

	vmovupd	(%rsi,%r11,8), %ymm2
	vmovupd	(%rcx,%r11,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	(%r9,%r11,8), %ymm4
	vmulpd	%ymm1, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi,%r11,8)

	addq	$4, %r11
	jmp	.Lgemver_stage1_vector_test

.Lgemver_stage1_tail_test:
	cmpq	%rbx, %r11
	jge	.Lgemver_stage1_next_row

	vmovsd	(%rsi,%r11,8), %xmm2
	vmovsd	(%rcx,%r11,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	(%r9,%r11,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovsd	%xmm2, (%rsi,%r11,8)

	incq	%r11
	jmp	.Lgemver_stage1_tail_test

.Lgemver_stage1_next_row:
	incq	%r10
	addq	%rdi, %rsi
	cmpq	%rbx, %r10
	jl	.Lgemver_stage1_row

	/*
	 * Stage 2, with the independent loops interchanged:
	 * for each j, update contiguous blocks of x using row j of A.
	 * For each individual x[i], additions still occur in increasing j order.
	 */
	movq	%r12, %rsi		/* current A row */
	xorl	%r10d, %r10d		/* j = 0 */

.Lgemver_stage2_outer:
	vbroadcastsd	(%r15,%r10,8), %ymm0	/* y[j] */
	xorl	%r11d, %r11d			/* i = 0 */

.Lgemver_stage2_vector_test:
	cmpq	%rax, %r11
	jge	.Lgemver_stage2_tail_test

	vmovupd	(%rsi,%r11,8), %ymm1
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r13,%r11,8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%r11,8)

	addq	$4, %r11
	jmp	.Lgemver_stage2_vector_test

.Lgemver_stage2_tail_test:
	cmpq	%rbx, %r11
	jge	.Lgemver_stage2_next_outer

	vmovsd	(%rsi,%r11,8), %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r13,%r11,8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%r11,8)

	incq	%r11
	jmp	.Lgemver_stage2_tail_test

.Lgemver_stage2_next_outer:
	incq	%r10
	addq	%rdi, %rsi
	cmpq	%rbx, %r10
	jl	.Lgemver_stage2_outer

	/* Stage 3: x[i] += z[i]. */
	xorl	%r10d, %r10d

.Lgemver_stage3_vector_test:
	cmpq	%rax, %r10
	jge	.Lgemver_stage3_tail_test

	vmovupd	(%r13,%r10,8), %ymm0
	vaddpd	(%rbp,%r10,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r13,%r10,8)

	addq	$4, %r10
	jmp	.Lgemver_stage3_vector_test

.Lgemver_stage3_tail_test:
	cmpq	%rbx, %r10
	jge	.Lgemver_stage4_initialize

	vmovsd	(%r13,%r10,8), %xmm0
	vaddsd	(%rbp,%r10,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r13,%r10,8)

	incq	%r10
	jmp	.Lgemver_stage3_tail_test

	/*
	 * Stage 4:
	 * w[i] = w[i] + sum_j (alpha*A[i,j])*x[j].
	 * Keep a scalar accumulator so additions occur in the stated j order.
	 */
.Lgemver_stage4_initialize:
	movq	%r12, %rsi		/* current A row */
	xorl	%r10d, %r10d		/* i = 0 */

.Lgemver_stage4_outer:
	vmovsd	(%r14,%r10,8), %xmm7	/* accumulator = initial w[i] */
	xorl	%r11d, %r11d		/* j = 0 */

.Lgemver_stage4_inner:
	cmpq	%rbx, %r11
	jge	.Lgemver_stage4_store

	vmovsd	(%rsi,%r11,8), %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0
	vmulsd	(%r13,%r11,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm7, %xmm7

	incq	%r11
	jmp	.Lgemver_stage4_inner

.Lgemver_stage4_store:
	vmovsd	%xmm7, (%r14,%r10,8)
	incq	%r10
	addq	%rdi, %rsi
	cmpq	%rbx, %r10
	jl	.Lgemver_stage4_outer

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
