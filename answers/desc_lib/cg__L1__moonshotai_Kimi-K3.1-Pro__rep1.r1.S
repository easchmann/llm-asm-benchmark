	.section .rodata
	.p2align 5
.LCsix:
	.double 6.0, 6.0, 6.0, 6.0

	.text

/*
 * Compute A(src) into dst.
 *
 * Input:
 *   %rsi = src
 *   %rdi = dst
 *
 * The grid dimensions and plane stride are in cg's stack frame.
 * Clobbers rax, rcx, rdx, r8-r11, xmm0, and ymm0-ymm1.
 */
	.macro APPLY_A
	movq	%rsi, %r10		/* current source row */
	movq	%rdi, %r11		/* current destination row */
	xorl	%r8d, %r8d		/* i */

.L_A_i\@:
	xorl	%r9d, %r9d		/* j */

.L_A_row\@:
	/*
	 * First form 6*u and apply the i and j neighbours.  The k
	 * neighbours are applied in a second pass over this row.
	 */
	xorl	%eax, %eax		/* k */
	movq	-64(%rbp), %rcx		/* nz - number of elements left */

.L_A_base_vec\@:
	cmpq	$4, %rcx
	jb	.L_A_base_scalar_check\@

	vmovupd	(%r10,%rax,8), %ymm0
	vmulpd	.LCsix(%rip), %ymm0, %ymm0

	testq	%r8, %r8
	jz	.L_A_bv_no_iminus\@
	movq	%rax, %rdx
	subq	-72(%rbp), %rdx		/* k - ny*nz */
	vsubpd	(%r10,%rdx,8), %ymm0, %ymm0
.L_A_bv_no_iminus\@:

	movq	-48(%rbp), %rdx
	decq	%rdx
	cmpq	%rdx, %r8
	jae	.L_A_bv_no_iplus\@
	movq	%rax, %rdx
	addq	-72(%rbp), %rdx		/* k + ny*nz */
	vsubpd	(%r10,%rdx,8), %ymm0, %ymm0
.L_A_bv_no_iplus\@:

	testq	%r9, %r9
	jz	.L_A_bv_no_jminus\@
	movq	%rax, %rdx
	subq	-64(%rbp), %rdx		/* k - nz */
	vsubpd	(%r10,%rdx,8), %ymm0, %ymm0
.L_A_bv_no_jminus\@:

	movq	-56(%rbp), %rdx
	decq	%rdx
	cmpq	%rdx, %r9
	jae	.L_A_bv_no_jplus\@
	movq	%rax, %rdx
	addq	-64(%rbp), %rdx		/* k + nz */
	vsubpd	(%r10,%rdx,8), %ymm0, %ymm0
.L_A_bv_no_jplus\@:

	vmovupd	%ymm0, (%r11,%rax,8)
	addq	$4, %rax
	subq	$4, %rcx
	jmp	.L_A_base_vec\@

.L_A_base_scalar_check\@:
	testq	%rcx, %rcx
	jz	.L_A_base_done\@

.L_A_base_scalar\@:
	vmovsd	(%r10,%rax,8), %xmm0
	vmulsd	.LCsix(%rip), %xmm0, %xmm0

	testq	%r8, %r8
	jz	.L_A_bs_no_iminus\@
	movq	%rax, %rdx
	subq	-72(%rbp), %rdx
	vsubsd	(%r10,%rdx,8), %xmm0, %xmm0
.L_A_bs_no_iminus\@:

	movq	-48(%rbp), %rdx
	decq	%rdx
	cmpq	%rdx, %r8
	jae	.L_A_bs_no_iplus\@
	movq	%rax, %rdx
	addq	-72(%rbp), %rdx
	vsubsd	(%r10,%rdx,8), %xmm0, %xmm0
.L_A_bs_no_iplus\@:

	testq	%r9, %r9
	jz	.L_A_bs_no_jminus\@
	movq	%rax, %rdx
	subq	-64(%rbp), %rdx
	vsubsd	(%r10,%rdx,8), %xmm0, %xmm0
.L_A_bs_no_jminus\@:

	movq	-56(%rbp), %rdx
	decq	%rdx
	cmpq	%rdx, %r9
	jae	.L_A_bs_no_jplus\@
	movq	%rax, %rdx
	addq	-64(%rbp), %rdx
	vsubsd	(%r10,%rdx,8), %xmm0, %xmm0
.L_A_bs_no_jplus\@:

	vmovsd	%xmm0, (%r11,%rax,8)
	incq	%rax
	decq	%rcx
	jnz	.L_A_base_scalar\@

.L_A_base_done\@:
	movq	-64(%rbp), %rcx		/* nz */
	cmpq	$1, %rcx
	jbe	.L_A_next_row\@

	/* k = 0: only the right-hand neighbour exists. */
	vmovsd	(%r11), %xmm0
	vsubsd	8(%r10), %xmm0, %xmm0
	vmovsd	%xmm0, (%r11)

	/* k = nz-1: only the left-hand neighbour exists. */
	leaq	-1(%rcx), %rax
	vmovsd	(%r11,%rax,8), %xmm0
	vsubsd	-8(%r10,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax,8)

	/* Interior k values: 1 through nz-2. */
	subq	$2, %rcx
	movl	$1, %eax

.L_A_k_vec_check\@:
	cmpq	$4, %rcx
	jb	.L_A_k_scalar_check\@

	vmovupd	(%r11,%rax,8), %ymm0
	vsubpd	-8(%r10,%rax,8), %ymm0, %ymm0
	vsubpd	8(%r10,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r11,%rax,8)

	addq	$4, %rax
	subq	$4, %rcx
	jmp	.L_A_k_vec_check\@

.L_A_k_scalar_check\@:
	testq	%rcx, %rcx
	jz	.L_A_next_row\@

.L_A_k_scalar\@:
	vmovsd	(%r11,%rax,8), %xmm0
	vsubsd	-8(%r10,%rax,8), %xmm0, %xmm0
	vsubsd	8(%r10,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r11,%rax,8)

	incq	%rax
	decq	%rcx
	jnz	.L_A_k_scalar\@

.L_A_next_row\@:
	movq	-64(%rbp), %rcx
	leaq	(%r10,%rcx,8), %r10
	leaq	(%r11,%rcx,8), %r11

	incq	%r9
	cmpq	-56(%rbp), %r9		/* j < ny? */
	jb	.L_A_row\@

	incq	%r8
	cmpq	-48(%rbp), %r8		/* i < nx? */
	jb	.L_A_i\@
	.endm

	.p2align 4
	.globl cg
	.type cg, @function
cg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$80, %rsp

	/* Local frame:
	 *  -48: nx, -56: ny, -64: nz, -72: ny*nz
	 *  -80: p, -88: q, -96: rr
	 * -104: denominator/alpha/beta, -112: rr_new
	 */
	movq	%rdi, -48(%rbp)
	movq	%rsi, -56(%rbp)
	movq	%rdx, -64(%rbp)
	movq	%rcx, %rbx		/* iters */
	movq	%r8, %r13		/* b */
	movq	%r9, %r12		/* x */
	movq	16(%rbp), %r14		/* work; also r */

	movq	%rdi, %rax
	imulq	%rsi, %rax
	imulq	%rdx, %rax
	movq	%rax, %r15		/* N = nx*ny*nz */

	movq	%rsi, %rcx
	imulq	%rdx, %rcx
	movq	%rcx, -72(%rbp)		/* plane stride = ny*nz */

	leaq	(%r14,%rax,8), %rcx
	movq	%rcx, -80(%rbp)		/* p = work + N */
	leaq	(%rcx,%rax,8), %rcx
	movq	%rcx, -88(%rbp)		/* q = work + 2*N */

	/* r = A(x), to be changed below into b-A(x). */
	movq	%r12, %rsi
	movq	%r14, %rdi
	APPLY_A

	/* r = b-r, p = r, and rr = r.r */
	movq	-80(%rbp), %r8
	xorl	%eax, %eax
	movq	%r15, %rcx
	vxorpd	%ymm2, %ymm2, %ymm2

.L_init_vec:
	cmpq	$4, %rcx
	jb	.L_init_reduce

	vmovupd	(%r13,%rax,8), %ymm0
	vsubpd	(%r14,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r14,%rax,8)
	vmovupd	%ymm0, (%r8,%rax,8)
	vmulpd	%ymm0, %ymm0, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2

	addq	$4, %rax
	subq	$4, %rcx
	jmp	.L_init_vec

.L_init_reduce:
	vextractf128 $1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2

	testq	%rcx, %rcx
	jz	.L_init_done

.L_init_scalar:
	vmovsd	(%r13,%rax,8), %xmm0
	vsubsd	(%r14,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%rax,8)
	vmovsd	%xmm0, (%r8,%rax,8)
	vmulsd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2

	incq	%rax
	decq	%rcx
	jnz	.L_init_scalar

.L_init_done:
	vmovsd	%xmm2, -96(%rbp)
	testq	%rbx, %rbx
	jz	.L_return

.L_iteration:
	/* q = A(p) */
	movq	-80(%rbp), %rsi
	movq	-88(%rbp), %rdi
	APPLY_A

	/* Compute p.q */
	movq	-80(%rbp), %r8
	movq	-88(%rbp), %r9
	xorl	%eax, %eax
	movq	%r15, %rcx
	vxorpd	%ymm2, %ymm2, %ymm2

.L_pq_vec:
	cmpq	$4, %rcx
	jb	.L_pq_reduce

	vmovupd	(%r8,%rax,8), %ymm0
	vmulpd	(%r9,%rax,8), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm2, %ymm2

	addq	$4, %rax
	subq	$4, %rcx
	jmp	.L_pq_vec

.L_pq_reduce:
	vextractf128 $1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2

	testq	%rcx, %rcx
	jz	.L_pq_done

.L_pq_scalar:
	vmovsd	(%r8,%rax,8), %xmm0
	vmulsd	(%r9,%rax,8), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm2, %xmm2

	incq	%rax
	decq	%rcx
	jnz	.L_pq_scalar

.L_pq_done:
	/* alpha = rr / (p.q) */
	vmovsd	%xmm2, -104(%rbp)
	vmovsd	-96(%rbp), %xmm0
	vdivsd	-104(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, -104(%rbp)

	/* x += alpha*p, r -= alpha*q, and rr_new = r.r */
	vbroadcastsd -104(%rbp), %ymm3
	xorl	%eax, %eax
	movq	%r15, %rcx
	vxorpd	%ymm2, %ymm2, %ymm2

.L_update_vec:
	cmpq	$4, %rcx
	jb	.L_update_reduce

	vmovupd	(%r12,%rax,8), %ymm0
	vmulpd	(%r8,%rax,8), %ymm3, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r12,%rax,8)

	vmovupd	(%r14,%rax,8), %ymm0
	vmulpd	(%r9,%rax,8), %ymm3, %ymm1
	vsubpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r14,%rax,8)

	vmulpd	%ymm0, %ymm0, %ymm1
	vaddpd	%ymm1, %ymm2, %ymm2

	addq	$4, %rax
	subq	$4, %rcx
	jmp	.L_update_vec

.L_update_reduce:
	vextractf128 $1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vunpckhpd %xmm2, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2

	testq	%rcx, %rcx
	jz	.L_update_done

.L_update_scalar:
	vmovsd	(%r12,%rax,8), %xmm0
	vmulsd	(%r8,%rax,8), %xmm3, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r12,%rax,8)

	vmovsd	(%r14,%rax,8), %xmm0
	vmulsd	(%r9,%rax,8), %xmm3, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%rax,8)

	vmulsd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm2, %xmm2

	incq	%rax
	decq	%rcx
	jnz	.L_update_scalar

.L_update_done:
	vmovsd	%xmm2, -112(%rbp)	/* rr_new */

	/* beta = rr_new / rr */
	vmovsd	-112(%rbp), %xmm0
	vdivsd	-96(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, -104(%rbp)

	/* p = r + beta*p */
	movq	-80(%rbp), %r8
	vbroadcastsd -104(%rbp), %ymm3
	xorl	%eax, %eax
	movq	%r15, %rcx

.L_pupdate_vec:
	cmpq	$4, %rcx
	jb	.L_pupdate_scalar_check

	vmovupd	(%r8,%rax,8), %ymm0
	vmulpd	%ymm3, %ymm0, %ymm0
	vaddpd	(%r14,%rax,8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r8,%rax,8)

	addq	$4, %rax
	subq	$4, %rcx
	jmp	.L_pupdate_vec

.L_pupdate_scalar_check:
	testq	%rcx, %rcx
	jz	.L_pupdate_done

.L_pupdate_scalar:
	vmovsd	(%r8,%rax,8), %xmm0
	vmulsd	%xmm3, %xmm0, %xmm0
	vaddsd	(%r14,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r8,%rax,8)

	incq	%rax
	decq	%rcx
	jnz	.L_pupdate_scalar

.L_pupdate_done:
	vmovsd	-112(%rbp), %xmm0
	vmovsd	%xmm0, -96(%rbp)	/* rr = rr_new */

	decq	%rbx
	jnz	.L_iteration

.L_return:
	vmovsd	-96(%rbp), %xmm0
	vzeroupper

	addq	$80, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size cg, .-cg
	.section .note.GNU-stack,"",@progbits
