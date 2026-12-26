	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	/* After 6 pushes: B=[rsp+56], C=[rsp+64], D=[rsp+72] */

	movq	%rdi, %r12		/* r12 = ni */
	movq	%rsi, %r13		/* r13 = nj */
	movq	%rdx, %r14		/* r14 = nk */
	movq	%rcx, %r15		/* r15 = nl */
	movq	%r8, %rbx		/* rbx = tmp */
	movq	%r9, %rbp		/* rbp = A */
	movq	56(%rsp), %r8		/* r8  = B */
	movq	72(%rsp), %r10		/* r10 = D */

	vbroadcastsd %xmm0, %ymm7	/* ymm7 = alpha x4 */
	vbroadcastsd %xmm1, %ymm6	/* ymm6 = beta  x4 */
	vxorpd	%ymm2, %ymm2, %ymm2	/* ymm2 = 0.0   x4 */

	/* ================= Phase 1: tmp = alpha * A * B ================= */
	movq	%r13, %r9
	andq	$-4, %r9		/* r9 = nj4 = nj & -4 */

	xorq	%r11, %r11		/* i = 0 */
.Lp1_i:
	cmpq	%r12, %r11
	jge	.Lp1_done

	movq	%r11, %rax
	imulq	%r14, %rax
	leaq	(%rbp,%rax,8), %rax	/* rax = &A[i][0] */
	movq	%r11, %rdi
	imulq	%r13, %rdi
	leaq	(%rbx,%rdi,8), %rdi	/* rdi = &tmp[i][0] */

	/* zero tmp row i */
	xorq	%rcx, %rcx		/* j = 0 */
.Lp1_zv:
	cmpq	%r9, %rcx
	jge	.Lp1_zs
	vmovupd	%ymm2, (%rdi,%rcx,8)
	addq	$4, %rcx
	jmp	.Lp1_zv
.Lp1_zs:
	cmpq	%r13, %rcx
	jge	.Lp1_z_done
	vmovsd	%xmm2, (%rdi,%rcx,8)
	addq	$1, %rcx
	jmp	.Lp1_zs
.Lp1_z_done:

	/* k loop: 0 .. nk-1 */
	xorq	%rdx, %rdx		/* k = 0 */
.Lp1_k:
	cmpq	%r14, %rdx
	jge	.Lp1_k_done

	movq	%rdx, %rsi
	imulq	%r13, %rsi
	leaq	(%r8,%rsi,8), %rsi	/* rsi = &B[k][0] */

	vbroadcastsd (%rax,%rdx,8), %ymm0
	vmulpd	%ymm7, %ymm0, %ymm0	/* ymm0 = (alpha*A[i][k]) x4 */

	/* j vector loop: 0 .. nj4-1 */
	xorq	%rcx, %rcx		/* j = 0 */
.Lp1_jv:
	cmpq	%r9, %rcx
	jge	.Lp1_js
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rdi,%rcx,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdi,%rcx,8)
	addq	$4, %rcx
	jmp	.Lp1_jv
	/* j scalar tail: nj4 .. nj-1 */
.Lp1_js:
	cmpq	%r13, %rcx
	jge	.Lp1_j_done
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rdi,%rcx,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi,%rcx,8)
	addq	$1, %rcx
	jmp	.Lp1_js
.Lp1_j_done:

	addq	$1, %rdx
	jmp	.Lp1_k
.Lp1_k_done:

	addq	$1, %r11
	jmp	.Lp1_i
.Lp1_done:

	/* ================= Phase 2: D = tmp * C + beta * D ================= */
	movq	64(%rsp), %r9		/* r9 = C */
	movq	%r15, %r8
	andq	$-4, %r8		/* r8 = nl4 = nl & -4 */

	xorq	%r11, %r11		/* i = 0 */
.Lp2_i:
	cmpq	%r12, %r11
	jge	.Lp2_done

	movq	%r11, %rdi
	imulq	%r13, %rdi
	leaq	(%rbx,%rdi,8), %rdi	/* rdi = &tmp[i][0] */
	movq	%r11, %rax
	imulq	%r15, %rax
	leaq	(%r10,%rax,8), %rax	/* rax = &D[i][0] */

	/* scale D row i by beta */
	xorq	%rcx, %rcx		/* j = 0 */
.Lp2_sv:
	cmpq	%r8, %rcx
	jge	.Lp2_ss
	vmovupd	(%rax,%rcx,8), %ymm1
	vmulpd	%ymm6, %ymm1, %ymm1
	vmovupd	%ymm1, (%rax,%rcx,8)
	addq	$4, %rcx
	jmp	.Lp2_sv
.Lp2_ss:
	cmpq	%r15, %rcx
	jge	.Lp2_s_done
	vmovsd	(%rax,%rcx,8), %xmm1
	vmulsd	%xmm6, %xmm1, %xmm1
	vmovsd	%xmm1, (%rax,%rcx,8)
	addq	$1, %rcx
	jmp	.Lp2_ss
.Lp2_s_done:

	/* k loop: 0 .. nj-1 */
	xorq	%rdx, %rdx		/* k = 0 */
.Lp2_k:
	cmpq	%r13, %rdx
	jge	.Lp2_k_done

	movq	%rdx, %rsi
	imulq	%r15, %rsi
	leaq	(%r9,%rsi,8), %rsi	/* rsi = &C[k][0] */

	vbroadcastsd (%rdi,%rdx,8), %ymm0	/* ymm0 = tmp[i][k] x4 */

	/* j vector loop: 0 .. nl4-1 */
	xorq	%rcx, %rcx		/* j = 0 */
.Lp2_jv:
	cmpq	%r8, %rcx
	jge	.Lp2_js
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rax,%rcx,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rax,%rcx,8)
	addq	$4, %rcx
	jmp	.Lp2_jv
	/* j scalar tail: nl4 .. nl-1 */
.Lp2_js:
	cmpq	%r15, %rcx
	jge	.Lp2_j_done
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rax,%rcx,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rax,%rcx,8)
	addq	$1, %rcx
	jmp	.Lp2_js
.Lp2_j_done:

	addq	$1, %rdx
	jmp	.Lp2_k
.Lp2_k_done:

	addq	$1, %r11
	jmp	.Lp2_i
.Lp2_done:

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
