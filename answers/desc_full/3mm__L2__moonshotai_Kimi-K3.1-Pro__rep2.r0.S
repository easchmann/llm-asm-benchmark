	.text
	.globl	mm3
	.type	mm3, @function
mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$64, %rsp

	/* Save dimensions and arguments. */
	movq	%rdi, %r12		/* ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* nl */
	movq	%r8,  %rbx		/* nm */
	movq	%r9,  -96(%rbp)		/* E */

	movq	16(%rbp), %rax
	movq	%rax, -48(%rbp)		/* A */
	movq	24(%rbp), %rax
	movq	%rax, -56(%rbp)		/* B */
	movq	32(%rbp), %rax
	movq	%rax, -64(%rbp)		/* F */
	movq	40(%rbp), %rax
	movq	%rax, -72(%rbp)		/* C */
	movq	48(%rbp), %rax
	movq	%rax, -80(%rbp)		/* D */
	movq	56(%rbp), %rax
	movq	%rax, -88(%rbp)		/* G */

	/*
	 * E = A * B.
	 * For each row, clear E, then accumulate one k at a time.  The inner
	 * loops traverse B and E contiguously and use four-wide AVX vectors.
	 */
	movq	-48(%rbp), %r8		/* current A row */
	movq	-96(%rbp), %r9		/* current E row */
	xorl	%r10d, %r10d		/* i */

.L_ab_i:
	cmpq	%r12, %r10
	jae	.L_ab_done

	movq	%r13, %rdx
	andq	$-4, %rdx		/* nj rounded down to a multiple of 4 */
	xorl	%esi, %esi		/* j */
	vxorpd	%ymm0, %ymm0, %ymm0

.L_ab_zero_vec:
	cmpq	%rdx, %rsi
	jae	.L_ab_zero_tail
	vmovupd	%ymm0, (%r9,%rsi,8)
	addq	$4, %rsi
	jmp	.L_ab_zero_vec

.L_ab_zero_tail:
	cmpq	%r13, %rsi
	jae	.L_ab_k_setup
	vmovsd	%xmm0, (%r9,%rsi,8)
	incq	%rsi
	jmp	.L_ab_zero_tail

.L_ab_k_setup:
	movq	-56(%rbp), %rdi		/* current B row */
	xorl	%ecx, %ecx		/* k */

.L_ab_k:
	vbroadcastsd	(%r8,%rcx,8), %ymm0	/* A[i,k] */
	xorl	%esi, %esi		/* j */

.L_ab_j_vec:
	cmpq	%rdx, %rsi
	jae	.L_ab_j_tail
	vmovupd	(%rdi,%rsi,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r9,%rsi,8), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r9,%rsi,8)
	addq	$4, %rsi
	jmp	.L_ab_j_vec

.L_ab_j_tail:
	cmpq	%r13, %rsi
	jae	.L_ab_k_next
	vmovsd	(%rdi,%rsi,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r9,%rsi,8), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%r9,%rsi,8)
	incq	%rsi
	jmp	.L_ab_j_tail

.L_ab_k_next:
	incq	%rcx
	leaq	(%rdi,%r13,8), %rdi	/* next B row: nj elements */
	cmpq	%r14, %rcx
	jb	.L_ab_k

	incq	%r10
	leaq	(%r8,%r14,8), %r8	/* next A row: nk elements */
	leaq	(%r9,%r13,8), %r9	/* next E row: nj elements */
	jmp	.L_ab_i

.L_ab_done:
	/* F = C * D. */
	movq	-72(%rbp), %r8		/* current C row */
	movq	-64(%rbp), %r9		/* current F row */
	xorl	%r10d, %r10d		/* i, over nj rows */

.L_cd_i:
	cmpq	%r13, %r10
	jae	.L_cd_done

	movq	%r15, %rdx
	andq	$-4, %rdx		/* nl rounded down to a multiple of 4 */
	xorl	%esi, %esi		/* j */
	vxorpd	%ymm0, %ymm0, %ymm0

.L_cd_zero_vec:
	cmpq	%rdx, %rsi
	jae	.L_cd_zero_tail
	vmovupd	%ymm0, (%r9,%rsi,8)
	addq	$4, %rsi
	jmp	.L_cd_zero_vec

.L_cd_zero_tail:
	cmpq	%r15, %rsi
	jae	.L_cd_k_setup
	vmovsd	%xmm0, (%r9,%rsi,8)
	incq	%rsi
	jmp	.L_cd_zero_tail

.L_cd_k_setup:
	movq	-80(%rbp), %rdi		/* current D row */
	xorl	%ecx, %ecx		/* k */

.L_cd_k:
	vbroadcastsd	(%r8,%rcx,8), %ymm0	/* C[i,k] */
	xorl	%esi, %esi		/* j */

.L_cd_j_vec:
	cmpq	%rdx, %rsi
	jae	.L_cd_j_tail
	vmovupd	(%rdi,%rsi,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r9,%rsi,8), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r9,%rsi,8)
	addq	$4, %rsi
	jmp	.L_cd_j_vec

.L_cd_j_tail:
	cmpq	%r15, %rsi
	jae	.L_cd_k_next
	vmovsd	(%rdi,%rsi,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r9,%rsi,8), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%r9,%rsi,8)
	incq	%rsi
	jmp	.L_cd_j_tail

.L_cd_k_next:
	incq	%rcx
	leaq	(%rdi,%r15,8), %rdi	/* next D row: nl elements */
	cmpq	%rbx, %rcx
	jb	.L_cd_k

	incq	%r10
	leaq	(%r8,%rbx,8), %r8	/* next C row: nm elements */
	leaq	(%r9,%r15,8), %r9	/* next F row: nl elements */
	jmp	.L_cd_i

.L_cd_done:
	/* G = E * F. */
	movq	-96(%rbp), %r8		/* current E row */
	movq	-88(%rbp), %r9		/* current G row */
	xorl	%r10d, %r10d		/* i, over ni rows */

.L_g_i:
	cmpq	%r12, %r10
	jae	.L_g_done

	movq	%r15, %rdx
	andq	$-4, %rdx		/* nl rounded down to a multiple of 4 */
	xorl	%esi, %esi		/* j */
	vxorpd	%ymm0, %ymm0, %ymm0

.L_g_zero_vec:
	cmpq	%rdx, %rsi
	jae	.L_g_zero_tail
	vmovupd	%ymm0, (%r9,%rsi,8)
	addq	$4, %rsi
	jmp	.L_g_zero_vec

.L_g_zero_tail:
	cmpq	%r15, %rsi
	jae	.L_g_k_setup
	vmovsd	%xmm0, (%r9,%rsi,8)
	incq	%rsi
	jmp	.L_g_zero_tail

.L_g_k_setup:
	movq	-64(%rbp), %rdi		/* current F row */
	xorl	%ecx, %ecx		/* k */

.L_g_k:
	vbroadcastsd	(%r8,%rcx,8), %ymm0	/* E[i,k] */
	xorl	%esi, %esi		/* j */

.L_g_j_vec:
	cmpq	%rdx, %rsi
	jae	.L_g_j_tail
	vmovupd	(%rdi,%rsi,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r9,%rsi,8), %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r9,%rsi,8)
	addq	$4, %rsi
	jmp	.L_g_j_vec

.L_g_j_tail:
	cmpq	%r15, %rsi
	jae	.L_g_k_next
	vmovsd	(%rdi,%rsi,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r9,%rsi,8), %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%r9,%rsi,8)
	incq	%rsi
	jmp	.L_g_j_tail

.L_g_k_next:
	incq	%rcx
	leaq	(%rdi,%r15,8), %rdi	/* next F row: nl elements */
	cmpq	%r13, %rcx
	jb	.L_g_k

	incq	%r10
	leaq	(%r8,%r13,8), %r8	/* next E row: nj elements */
	leaq	(%r9,%r15,8), %r9	/* next G row: nl elements */
	jmp	.L_g_i

.L_g_done:
	vzeroupper
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
