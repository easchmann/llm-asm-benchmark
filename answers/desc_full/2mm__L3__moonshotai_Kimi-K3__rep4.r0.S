	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	/* Stack arguments: 8(%rsp)=B, 16(%rsp)=C, 24(%rsp)=D at entry.
	   Registers: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A,
	   xmm0=alpha, xmm1=beta. */
	mov	8(%rsp), %r10		/* B */
	mov	16(%rsp), %r11		/* C */
	mov	24(%rsp), %rax		/* D */
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$16, %rsp
	mov	%rax, %rbx		/* D */

	/* ============ Phase 1: tmp = alpha * A * B ============ */
	/* 0(%rsp) = nj & ~3 (vector bound for j loops) */
	mov	%rsi, %rax
	and	$-4, %rax
	mov	%rax, 0(%rsp)

	vxorpd	%ymm2, %ymm2, %ymm2
	xor	%r12, %r12		/* i = 0 */
.Lp1_i:
	cmp	%rdi, %r12
	jge	.Lp1_done

	/* r15 = tmp + i*nj*8 ; rbp = A + i*nk*8 */
	mov	%r12, %rax
	imul	%rsi, %rax
	lea	(%r8,%rax,8), %r15
	mov	%r12, %rax
	imul	%rdx, %rax
	lea	(%r9,%rax,8), %rbp

	/* zero tmp row i */
	xor	%r14, %r14
.Lp1_zv:
	cmp	0(%rsp), %r14
	jge	.Lp1_zs
	vmovupd	%ymm2, (%r15,%r14,8)
	add	$4, %r14
	jmp	.Lp1_zv
.Lp1_zs:
	cmp	%rsi, %r14
	jge	.Lp1_zdone
	vmovsd	%xmm2, (%r15,%r14,8)
	add	$1, %r14
	jmp	.Lp1_zs
.Lp1_zdone:

	/* for k: tmp[i][:] += (alpha*A[i][k]) * B[k][:] */
	xor	%r13, %r13		/* k = 0 */
.Lp1_k:
	cmp	%rdx, %r13
	jge	.Lp1_inext
	vmovsd	(%rbp,%r13,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3	/* alpha * A[i][k] */
	vbroadcastsd %xmm3, %ymm3
	/* rax = B + k*nj*8 */
	mov	%r13, %rax
	imul	%rsi, %rax
	lea	(%r10,%rax,8), %rax

	xor	%r14, %r14		/* j = 0 */
.Lp1_jv:
	cmp	0(%rsp), %r14
	jge	.Lp1_js
	vmulpd	(%rax,%r14,8), %ymm3, %ymm5
	vmovupd	(%r15,%r14,8), %ymm4
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r15,%r14,8)
	add	$4, %r14
	jmp	.Lp1_jv
.Lp1_js:
	cmp	%rsi, %r14
	jge	.Lp1_knext
	vmulsd	(%rax,%r14,8), %xmm3, %xmm5
	vmovsd	(%r15,%r14,8), %xmm4
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r15,%r14,8)
	add	$1, %r14
	jmp	.Lp1_js
.Lp1_knext:
	add	$1, %r13
	jmp	.Lp1_k
.Lp1_inext:
	add	$1, %r12
	jmp	.Lp1_i
.Lp1_done:

	/* ============ Phase 2: D = beta*D + tmp * C ============ */
	/* 8(%rsp) = nl & ~3 */
	mov	%rcx, %rax
	and	$-4, %rax
	mov	%rax, 8(%rsp)
	vbroadcastsd %xmm1, %ymm2	/* beta */

	xor	%r12, %r12		/* i = 0 */
.Lp2_i:
	cmp	%rdi, %r12
	jge	.Lp2_done

	/* r15 = D + i*nl*8 ; rbp = tmp + i*nj*8 */
	mov	%r12, %rax
	imul	%rcx, %rax
	lea	(%rbx,%rax,8), %r15
	mov	%r12, %rax
	imul	%rsi, %rax
	lea	(%r8,%rax,8), %rbp

	/* D[i][:] *= beta */
	xor	%r14, %r14
.Lp2_sv:
	cmp	8(%rsp), %r14
	jge	.Lp2_ss
	vmovupd	(%r15,%r14,8), %ymm4
	vmulpd	%ymm2, %ymm4, %ymm4
	vmovupd	%ymm4, (%r15,%r14,8)
	add	$4, %r14
	jmp	.Lp2_sv
.Lp2_ss:
	cmp	%rcx, %r14
	jge	.Lp2_sdone
	vmovsd	(%r15,%r14,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, (%r15,%r14,8)
	add	$1, %r14
	jmp	.Lp2_ss
.Lp2_sdone:

	/* for k in [0,nj): D[i][:] += tmp[i][k] * C[k][:] */
	xor	%r13, %r13		/* k = 0 */
.Lp2_k:
	cmp	%rsi, %r13
	jge	.Lp2_inext
	vbroadcastsd (%rbp,%r13,8), %ymm3	/* tmp[i][k] */
	/* rax = C + k*nl*8 */
	mov	%r13, %rax
	imul	%rcx, %rax
	lea	(%r11,%rax,8), %rax

	xor	%r14, %r14		/* j = 0 */
.Lp2_jv:
	cmp	8(%rsp), %r14
	jge	.Lp2_js
	vmulpd	(%rax,%r14,8), %ymm3, %ymm5
	vmovupd	(%r15,%r14,8), %ymm4
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r15,%r14,8)
	add	$4, %r14
	jmp	.Lp2_jv
.Lp2_js:
	cmp	%rcx, %r14
	jge	.Lp2_knext
	vmulsd	(%rax,%r14,8), %xmm3, %xmm5
	vmovsd	(%r15,%r14,8), %xmm4
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r15,%r14,8)
	add	$1, %r14
	jmp	.Lp2_js
.Lp2_knext:
	add	$1, %r13
	jmp	.Lp2_k
.Lp2_inext:
	add	$1, %r12
	jmp	.Lp2_i
.Lp2_done:

	vzeroupper
	add	$16, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
