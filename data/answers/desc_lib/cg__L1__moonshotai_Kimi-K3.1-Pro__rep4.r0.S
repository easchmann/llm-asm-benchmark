	.section .rodata
	.p2align 3
.Lcg_six:
	.double 6.0

	.text

	/*
	 * Compute dst = A(src).
	 *
	 * dst is first set to 6*src.  The i, j and k contributions are then
	 * applied in that order.  Thus, for every grid point, the subtractions
	 * occur in the order shown in the function specification.
	 *
	 * Preserves rbx, r12-r15, rbp and xmm13-xmm15.
	 */
	.macro CG_APPLY src, dst
	movq	\src, %r8
	movq	\dst, %r9

	/* dst = 6*src. */
	vbroadcastsd	.Lcg_six(%rip), %ymm4
	movq	%r8, %rsi
	movq	%r9, %rdi
	movq	-80(%rbp), %rcx
.Lca_init_vec\@:
	cmpq	$4, %rcx
	jb	.Lca_init_tail_test\@
	vmovupd	(%rsi), %ymm0
	vmulpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rsi
	addq	$32, %rdi
	subq	$4, %rcx
	jmp	.Lca_init_vec\@
.Lca_init_tail_test\@:
	testq	%rcx, %rcx
	jz	.Lca_init_done\@
.Lca_init_tail\@:
	vmovsd	(%rsi), %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rsi
	addq	$8, %rdi
	decq	%rcx
	jnz	.Lca_init_tail\@
.Lca_init_done\@:

	/* Neighbours in the i direction. */
	cmpq	$1, -48(%rbp)
	je	.Lca_i_done\@
	movq	\src, %rsi
	movq	\dst, %rdi
	movq	-72(%rbp), %r11
	shlq	$3, %r11
	movq	-48(%rbp), %rcx
	decq	%rcx
.Lca_i_pair\@:
	leaq	(%rsi,%r11), %rdx
	leaq	(%rdi,%r11), %r8
	movq	-72(%rbp), %r10
.Lca_i_vec\@:
	cmpq	$4, %r10
	jb	.Lca_i_tail_test\@
	vmovupd	(%rdi), %ymm0
	vsubpd	(%rdx), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)
	vmovupd	(%r8), %ymm0
	vsubpd	(%rsi), %ymm0, %ymm0
	vmovupd	%ymm0, (%r8)
	addq	$32, %rsi
	addq	$32, %rdi
	addq	$32, %rdx
	addq	$32, %r8
	subq	$4, %r10
	jmp	.Lca_i_vec\@
.Lca_i_tail_test\@:
	testq	%r10, %r10
	jz	.Lca_i_pair_done\@
.Lca_i_tail\@:
	vmovsd	(%rdi), %xmm0
	vsubsd	(%rdx), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)
	vmovsd	(%r8), %xmm0
	vsubsd	(%rsi), %xmm0, %xmm0
	vmovsd	%xmm0, (%r8)
	addq	$8, %rsi
	addq	$8, %rdi
	addq	$8, %rdx
	addq	$8, %r8
	decq	%r10
	jnz	.Lca_i_tail\@
.Lca_i_pair_done\@:
	decq	%rcx
	jnz	.Lca_i_pair\@
.Lca_i_done\@:

	/* Neighbours in the j direction. */
	cmpq	$1, -56(%rbp)
	je	.Lca_j_done\@
	movq	\src, %rsi
	movq	\dst, %rdi
	movq	-64(%rbp), %r11
	shlq	$3, %r11
	movq	-48(%rbp), %rax
.Lca_j_plane\@:
	movq	-56(%rbp), %rcx
	decq	%rcx
.Lca_j_pair\@:
	leaq	(%rsi,%r11), %rdx
	leaq	(%rdi,%r11), %r8
	movq	-64(%rbp), %r10
.Lca_j_vec\@:
	cmpq	$4, %r10
	jb	.Lca_j_tail_test\@
	vmovupd	(%rdi), %ymm0
	vsubpd	(%rdx), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi)
	vmovupd	(%r8), %ymm0
	vsubpd	(%rsi), %ymm0, %ymm0
	vmovupd	%ymm0, (%r8)
	addq	$32, %rsi
	addq	$32, %rdi
	addq	$32, %rdx
	addq	$32, %r8
	subq	$4, %r10
	jmp	.Lca_j_vec\@
.Lca_j_tail_test\@:
	testq	%r10, %r10
	jz	.Lca_j_pair_done\@
.Lca_j_tail\@:
	vmovsd	(%rdi), %xmm0
	vsubsd	(%rdx), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)
	vmovsd	(%r8), %xmm0
	vsubsd	(%rsi), %xmm0, %xmm0
	vmovsd	%xmm0, (%r8)
	addq	$8, %rsi
	addq	$8, %rdi
	addq	$8, %rdx
	addq	$8, %r8
	decq	%r10
	jnz	.Lca_j_tail\@
.Lca_j_pair_done\@:
	decq	%rcx
	jnz	.Lca_j_pair\@
	/* Skip the last row of this i-plane. */
	addq	%r11, %rsi
	addq	%r11, %rdi
	decq	%rax
	jnz	.Lca_j_plane\@
.Lca_j_done\@:

	/* Neighbours in the k direction. */
	cmpq	$1, -64(%rbp)
	je	.Lca_done\@
	movq	\src, %rsi
	movq	\dst, %rdi
	movq	-48(%rbp), %rax
	imulq	-56(%rbp), %rax
.Lca_k_row\@:
	/* First element has only a right neighbour. */
	vmovsd	(%rdi), %xmm0
	vsubsd	8(%rsi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi)

	/* Interior elements: subtract left, then right neighbour. */
	leaq	8(%rsi), %rdx
	leaq	8(%rdi), %r8
	movq	-64(%rbp), %r10
	subq	$2, %r10
.Lca_k_vec\@:
	cmpq	$4, %r10
	jb	.Lca_k_tail_test\@
	vmovupd	(%r8), %ymm0
	vsubpd	-8(%rdx), %ymm0, %ymm0
	vsubpd	8(%rdx), %ymm0, %ymm0
	vmovupd	%ymm0, (%r8)
	addq	$32, %rdx
	addq	$32, %r8
	subq	$4, %r10
	jmp	.Lca_k_vec\@
.Lca_k_tail_test\@:
	testq	%r10, %r10
	jz	.Lca_k_last\@
.Lca_k_tail\@:
	vmovsd	(%r8), %xmm0
	vsubsd	-8(%rdx), %xmm0, %xmm0
	vsubsd	8(%rdx), %xmm0, %xmm0
	vmovsd	%xmm0, (%r8)
	addq	$8, %rdx
	addq	$8, %r8
	decq	%r10
	jnz	.Lca_k_tail\@
.Lca_k_last\@:
	/* Last element has only a left neighbour. */
	vmovsd	(%r8), %xmm0
	vsubsd	-8(%rdx), %xmm0, %xmm0
	vmovsd	%xmm0, (%r8)
	leaq	8(%rdx), %rsi
	leaq	8(%r8), %rdi
	decq	%rax
	jnz	.Lca_k_row\@
.Lca_done\@:
	.endm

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
	subq	$56, %rsp

	/*
	 * Stack locals:
	 *   -48: nx       -56: ny       -64: nz
	 *   -72: ny*nz    -80: nx*ny*nz -88: iters
	 *
	 * r12 = r, r13 = p, r14 = q, r15 = x, initially rbx = b.
	 */
	movq	%rdi, -48(%rbp)
	movq	%rsi, -56(%rbp)
	movq	%rdx, -64(%rbp)
	movq	%rcx, -88(%rbp)
	movq	%r8, %rbx
	movq	%r9, %r15

	movq	%rsi, %rax
	imulq	%rdx, %rax
	movq	%rax, -72(%rbp)
	imulq	%rdi, %rax
	movq	%rax, -80(%rbp)

	movq	16(%rbp), %r12
	leaq	(%r12,%rax,8), %r13
	leaq	(%r13,%rax,8), %r14

	/* q = A(x), followed by r = b-q, p = r, rr = r.r. */
	CG_APPLY %r15, %r14

	movq	%rbx, %rsi
	movq	%r14, %rdi
	movq	%r12, %rdx
	movq	%r13, %r8
	movq	-80(%rbp), %rcx
	vxorpd	%ymm1, %ymm1, %ymm1
.Lcg_initial_vec:
	cmpq	$4, %rcx
	jb	.Lcg_initial_reduce
	vmovupd	(%rsi), %ymm0
	vsubpd	(%rdi), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)
	vmovupd	%ymm0, (%r8)
	vmulpd	%ymm0, %ymm0, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$32, %rsi
	addq	$32, %rdi
	addq	$32, %rdx
	addq	$32, %r8
	subq	$4, %rcx
	jmp	.Lcg_initial_vec
.Lcg_initial_reduce:
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	testq	%rcx, %rcx
	jz	.Lcg_initial_done
.Lcg_initial_tail:
	vmovsd	(%rsi), %xmm0
	vsubsd	(%rdi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)
	vmovsd	%xmm0, (%r8)
	vmulsd	%xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	addq	$8, %rsi
	addq	$8, %rdi
	addq	$8, %rdx
	addq	$8, %r8
	decq	%rcx
	jnz	.Lcg_initial_tail
.Lcg_initial_done:
	vmovapd	%xmm1, %xmm14

	movq	-88(%rbp), %rbx
	testq	%rbx, %rbx
	jz	.Lcg_return

.Lcg_iteration:
	/* q = A(p). */
	CG_APPLY %r13, %r14

	/* Compute p.q. */
	movq	%r13, %rsi
	movq	%r14, %rdi
	movq	-80(%rbp), %rcx
	vxorpd	%ymm1, %ymm1, %ymm1
.Lcg_pq_vec:
	cmpq	$4, %rcx
	jb	.Lcg_pq_reduce
	vmovupd	(%rsi), %ymm0
	vmulpd	(%rdi), %ymm0, %ymm0
	vaddpd	%ymm0, %ymm1, %ymm1
	addq	$32, %rsi
	addq	$32, %rdi
	subq	$4, %rcx
	jmp	.Lcg_pq_vec
.Lcg_pq_reduce:
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	testq	%rcx, %rcx
	jz	.Lcg_pq_done
.Lcg_pq_tail:
	vmovsd	(%rsi), %xmm0
	vmulsd	(%rdi), %xmm0, %xmm0
	vaddsd	%xmm0, %xmm1, %xmm1
	addq	$8, %rsi
	addq	$8, %rdi
	decq	%rcx
	jnz	.Lcg_pq_tail
.Lcg_pq_done:

	/* alpha = rr/(p.q). */
	vdivsd	%xmm1, %xmm14, %xmm13
	vbroadcastsd	%xmm13, %ymm4

	/*
	 * x += alpha*p, r -= alpha*q, and accumulate the new r.r.
	 */
	movq	%r13, %rsi
	movq	%r14, %rdi
	movq	%r15, %rdx
	movq	%r12, %r8
	movq	-80(%rbp), %rcx
	vxorpd	%ymm1, %ymm1, %ymm1
.Lcg_update_vec:
	cmpq	$4, %rcx
	jb	.Lcg_update_reduce
	vmovupd	(%rsi), %ymm0
	vmulpd	%ymm4, %ymm0, %ymm0
	vaddpd	(%rdx), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)

	vmovupd	(%rdi), %ymm2
	vmulpd	%ymm4, %ymm2, %ymm2
	vmovupd	(%r8), %ymm0
	vsubpd	%ymm2, %ymm0, %ymm0
	vmovupd	%ymm0, (%r8)

	vmulpd	%ymm0, %ymm0, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$32, %rsi
	addq	$32, %rdi
	addq	$32, %rdx
	addq	$32, %r8
	subq	$4, %rcx
	jmp	.Lcg_update_vec
.Lcg_update_reduce:
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vunpckhpd	%xmm1, %xmm1, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	testq	%rcx, %rcx
	jz	.Lcg_update_done
.Lcg_update_tail:
	vmovsd	(%rsi), %xmm0
	vmulsd	%xmm13, %xmm0, %xmm0
	vaddsd	(%rdx), %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)

	vmovsd	(%rdi), %xmm2
	vmulsd	%xmm13, %xmm2, %xmm2
	vmovsd	(%r8), %xmm0
	vsubsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%r8)

	vmulsd	%xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	addq	$8, %rsi
	addq	$8, %rdi
	addq	$8, %rdx
	addq	$8, %r8
	decq	%rcx
	jnz	.Lcg_update_tail
.Lcg_update_done:

	/* beta = rr_new/rr, then rr = rr_new. */
	vdivsd	%xmm14, %xmm1, %xmm13
	vmovapd	%xmm1, %xmm14
	vbroadcastsd	%xmm13, %ymm4

	/* p = r + beta*p. */
	movq	%r13, %rsi
	movq	%r12, %rdi
	movq	-80(%rbp), %rcx
.Lcg_p_vec:
	cmpq	$4, %rcx
	jb	.Lcg_p_tail_test
	vmovupd	(%rsi), %ymm0
	vmulpd	%ymm4, %ymm0, %ymm0
	vaddpd	(%rdi), %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi)
	addq	$32, %rsi
	addq	$32, %rdi
	subq	$4, %rcx
	jmp	.Lcg_p_vec
.Lcg_p_tail_test:
	testq	%rcx, %rcx
	jz	.Lcg_p_done
.Lcg_p_tail:
	vmovsd	(%rsi), %xmm0
	vmulsd	%xmm13, %xmm0, %xmm0
	vaddsd	(%rdi), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi)
	addq	$8, %rsi
	addq	$8, %rdi
	decq	%rcx
	jnz	.Lcg_p_tail
.Lcg_p_done:
	decq	%rbx
	jnz	.Lcg_iteration

.Lcg_return:
	vmovapd	%xmm14, %xmm0
	vzeroupper
	leaq	-40(%rbp), %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size cg, .-cg

	.section .note.GNU-stack,"",@progbits
