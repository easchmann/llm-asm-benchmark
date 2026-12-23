	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	/* Load stack-passed args (B, C, D) before touching %rsp */
	movq	8(%rsp), %r10		/* B  */
	movq	16(%rsp), %r11		/* C  */
	movq	24(%rsp), %rax		/* D  */
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rax, %rbx		/* rbx = D */
	subq	$16, %rsp
	movq	%rcx, (%rsp)		/* save nl */
	movq	%rdi, 8(%rsp)		/* save ni */

	/* ymm8 = alpha x4, ymm9 = beta x4 */
	vmovddup %xmm0, %xmm8
	vinsertf128 $1, %xmm8, %ymm8, %ymm8
	vmovddup %xmm1, %xmm9
	vinsertf128 $1, %xmm9, %ymm9, %ymm9

	movq	%rsi, %rdi
	andq	$-4, %rdi		/* nj & ~3 : vector limit for nj */

	movq	8(%rsp), %r12		/* i = ni (counting down) */
	movq	%r8, %r14		/* Trow = tmp + i*nj */
	movq	%r9, %r15		/* Arow = A + i*nk */

	/* ---------------- Phase 1: tmp = alpha * A * B ---------------- */
.Lp1_i:
	/* zero tmp row */
	vxorpd	%ymm0, %ymm0, %ymm0
	xorl	%eax, %eax
.Lp1_zv:
	cmpq	%rdi, %rax
	jae	.Lp1_zr
	vmovupd	%ymm0, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_zv
.Lp1_zr:
	cmpq	%rsi, %rax
	jae	.Lp1_zd
	vmovsd	%xmm0, (%r14,%rax,8)
	addq	$1, %rax
	jmp	.Lp1_zr
.Lp1_zd:
	/* for k: tmp[i][:] += A[i][k] * B[k][:] */
	xorl	%r13d, %r13d		/* k */
	movq	%r10, %rcx		/* Brow = B + k*nj */
.Lp1_k:
	vbroadcastsd (%r15,%r13,8), %ymm1	/* A[i][k] x4 */
	xorl	%eax, %eax
.Lp1_jv:
	cmpq	%rdi, %rax
	jae	.Lp1_jr
	vmovupd	(%rcx,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r14,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_jv
.Lp1_jr:
	cmpq	%rsi, %rax
	jae	.Lp1_jd
	vmovsd	(%rcx,%rax,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r14,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r14,%rax,8)
	addq	$1, %rax
	jmp	.Lp1_jr
.Lp1_jd:
	leaq	(%rcx,%rsi,8), %rcx	/* Brow += nj */
	incq	%r13
	cmpq	%rdx, %r13		/* k < nk */
	jb	.Lp1_k
	/* tmp row *= alpha */
	xorl	%eax, %eax
.Lp1_sv:
	cmpq	%rdi, %rax
	jae	.Lp1_sr
	vmovupd	(%r14,%rax,8), %ymm2
	vmulpd	%ymm8, %ymm2, %ymm2
	vmovupd	%ymm2, (%r14,%rax,8)
	addq	$4, %rax
	jmp	.Lp1_sv
.Lp1_sr:
	cmpq	%rsi, %rax
	jae	.Lp1_sd
	vmovsd	(%r14,%rax,8), %xmm2
	vmulsd	%xmm8, %xmm2, %xmm2
	vmovsd	%xmm2, (%r14,%rax,8)
	addq	$1, %rax
	jmp	.Lp1_sr
.Lp1_sd:
	leaq	(%r14,%rsi,8), %r14	/* Trow += nj */
	leaq	(%r15,%rdx,8), %r15	/* Arow += nk */
	decq	%r12
	jnz	.Lp1_i

	/* ---------------- Phase 2: D = beta*D + tmp * C ---------------- */
	movq	(%rsp), %rcx		/* rcx = nl */
	movq	%rcx, %rdi
	andq	$-4, %rdi		/* nl & ~3 : vector limit for nl */
	movq	8(%rsp), %r12		/* i = ni */
	movq	%r8, %r14		/* Trow = tmp + i*nj */
	movq	%rbx, %r15		/* Drow = D + i*nl */
.Lp2_i:
	/* D row *= beta */
	xorl	%eax, %eax
.Lp2_dv:
	cmpq	%rdi, %rax
	jae	.Lp2_dr
	vmovupd	(%r15,%rax,8), %ymm2
	vmulpd	%ymm9, %ymm2, %ymm2
	vmovupd	%ymm2, (%r15,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_dv
.Lp2_dr:
	cmpq	%rcx, %rax
	jae	.Lp2_dd
	vmovsd	(%r15,%rax,8), %xmm2
	vmulsd	%xmm9, %xmm2, %xmm2
	vmovsd	%xmm2, (%r15,%rax,8)
	addq	$1, %rax
	jmp	.Lp2_dr
.Lp2_dd:
	/* for j: D[i][:] += tmp[i][j] * C[j][:] */
	xorl	%r13d, %r13d		/* j */
	movq	%r11, %rdx		/* Crow = C + j*nl */
.Lp2_j:
	vbroadcastsd (%r14,%r13,8), %ymm1	/* tmp[i][j] x4 */
	xorl	%eax, %eax
.Lp2_lv:
	cmpq	%rdi, %rax
	jae	.Lp2_lr
	vmovupd	(%rdx,%rax,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r15,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r15,%rax,8)
	addq	$4, %rax
	jmp	.Lp2_lv
.Lp2_lr:
	cmpq	%rcx, %rax
	jae	.Lp2_ld
	vmovsd	(%rdx,%rax,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r15,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r15,%rax,8)
	addq	$1, %rax
	jmp	.Lp2_lr
.Lp2_ld:
	leaq	(%rdx,%rcx,8), %rdx	/* Crow += nl */
	incq	%r13
	cmpq	%rsi, %r13		/* j < nj */
	jb	.Lp2_j
	leaq	(%r14,%rsi,8), %r14	/* Trow += nj */
	leaq	(%r15,%rcx,8), %r15	/* Drow += nl */
	decq	%r12
	jnz	.Lp2_i

	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size	mm2, .-mm2
	.section .note.GNU-stack,"",@progbits
