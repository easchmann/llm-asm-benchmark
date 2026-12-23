	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$16, %rsp

	/* move arguments into persistent registers */
	mov	%rdi, %r12		/* r12 = ni */
	mov	%rsi, %r13		/* r13 = nj */
	mov	%rdx, %r14		/* r14 = nk */
	mov	%rcx, %r15		/* r15 = nl */
	mov	%r8,  %rbx		/* rbx = tmp */
					/* r9  = A (stays) */
	mov	16(%rbp), %r10		/* r10 = B */
	mov	32(%rbp), %rdi		/* rdi = D */
	/* C at 24(%rbp), loaded into r11 for phase 2 */
	/* xmm0 = alpha, xmm1 = beta */

	/* vector width limits: nj4 = nj & -4, nl4 = nl & -4 */
	mov	%r13, %rax
	and	$-4, %rax
	mov	%rax, (%rsp)		/* [rsp]   = nj4 */
	mov	%r15, %rax
	and	$-4, %rax
	mov	%rax, 8(%rsp)		/* [rsp+8] = nl4 */

	vbroadcastsd %xmm1, %ymm3	/* ymm3 = beta in all 4 lanes */

/* ================= phase 1: tmp = alpha * A * B ================= */
/* rsi = i, rax = Arow, r11 = tmpRow, rcx = jb, rdx = k, r8 = B ptr */
	xor	%esi, %esi		/* i = 0 */
.Lp1_i:
	cmp	%r12, %rsi
	jge	.Lp1_done

	mov	%rsi, %rax
	imul	%r14, %rax
	lea	(%r9,%rax,8), %rax	/* rax  = A   + 8*i*nk (Arow) */
	mov	%rsi, %r11
	imul	%r13, %r11
	lea	(%rbx,%r11,8), %r11	/* r11  = tmp + 8*i*nj (tmpRow) */

	xor	%ecx, %ecx		/* jb = 0 */

	/* ---- vector pass: columns jb in [0, nj4), 4 at a time ---- */
.Lp1_jvec:
	cmp	(%rsp), %rcx		/* jb < nj4 ? */
	jge	.Lp1_jvec_done
	vxorpd	%ymm4, %ymm4, %ymm4	/* acc = 0.0 */
	lea	(%r10,%rcx,8), %r8	/* r8 = &B[0][jb] */
	xor	%edx, %edx		/* k = 0 */
.Lp1_kvec:
	cmp	%r14, %rdx		/* k < nk ? */
	jge	.Lp1_kvec_done
	vmovsd	(%rax,%rdx,8), %xmm5	/* A[i][k] */
	vmulsd	%xmm5, %xmm0, %xmm5	/* sa = alpha * A[i][k] */
	vbroadcastsd %xmm5, %ymm5	/* sa in all lanes */
	vmulpd	(%r8), %ymm5, %ymm6	/* sa * B[k][jb..jb+3] */
	vaddpd	%ymm6, %ymm4, %ymm4	/* acc += product */
	lea	(%r8,%r13,8), %r8	/* advance B by one row (8*nj) */
	add	$1, %rdx
	jmp	.Lp1_kvec
.Lp1_kvec_done:
	vmovupd	%ymm4, (%r11,%rcx,8)	/* tmp[i][jb..jb+3] = acc */
	add	$4, %rcx
	jmp	.Lp1_jvec
.Lp1_jvec_done:

	/* ---- scalar remainder pass: columns jb in [nj4, nj) ---- */
.Lp1_jscal:
	cmp	%r13, %rcx		/* jb < nj ? */
	jge	.Lp1_jscal_done
	vxorpd	%xmm4, %xmm4, %xmm4	/* acc = 0.0 */
	lea	(%r10,%rcx,8), %r8	/* r8 = &B[0][jb] */
	xor	%edx, %edx		/* k = 0 */
.Lp1_kscal:
	cmp	%r14, %rdx		/* k < nk ? */
	jge	.Lp1_kscal_done
	vmovsd	(%rax,%rdx,8), %xmm5	/* A[i][k] */
	vmulsd	%xmm5, %xmm0, %xmm5	/* sa = alpha * A[i][k] */
	vmulsd	(%r8), %xmm5, %xmm6	/* sa * B[k][jb] */
	vaddsd	%xmm6, %xmm4, %xmm4	/* acc += product */
	lea	(%r8,%r13,8), %r8	/* advance B by one row */
	add	$1, %rdx
	jmp	.Lp1_kscal
.Lp1_kscal_done:
	vmovsd	%xmm4, (%r11,%rcx,8)	/* tmp[i][jb] = acc */
	add	$1, %rcx
	jmp	.Lp1_jscal
.Lp1_jscal_done:

	add	$1, %rsi
	jmp	.Lp1_i
.Lp1_done:

/* ================= phase 2: D = beta * D + tmp * C ================= */
/* rsi = i, rax = tmpRow, r9 = Drow, rcx = jb, rdx = k, r8 = C ptr */
	mov	24(%rbp), %r11		/* r11 = C */
	xor	%esi, %esi		/* i = 0 */
.Lp2_i:
	cmp	%r12, %rsi
	jge	.Lp2_done

	mov	%rsi, %rax
	imul	%r13, %rax
	lea	(%rbx,%rax,8), %rax	/* rax = tmp + 8*i*nj (tmpRow) */
	mov	%rsi, %r9
	imul	%r15, %r9
	lea	(%rdi,%r9,8), %r9	/* r9  = D   + 8*i*nl (Drow) */

	xor	%ecx, %ecx		/* jb = 0 */

	/* ---- vector pass: columns jb in [0, nl4), 4 at a time ---- */
.Lp2_jvec:
	cmp	8(%rsp), %rcx		/* jb < nl4 ? */
	jge	.Lp2_jvec_done
	vmovupd	(%r9,%rcx,8), %ymm4	/* acc = D[i][jb..jb+3] */
	vmulpd	%ymm3, %ymm4, %ymm4	/* acc *= beta */
	lea	(%r11,%rcx,8), %r8	/* r8 = &C[0][jb] */
	xor	%edx, %edx		/* k = 0 */
.Lp2_kvec:
	cmp	%r13, %rdx		/* k < nj ? */
	jge	.Lp2_kvec_done
	vbroadcastsd (%rax,%rdx,8), %ymm5 /* tmp[i][k] in all lanes */
	vmulpd	(%r8), %ymm5, %ymm6	/* tmp[i][k] * C[k][jb..jb+3] */
	vaddpd	%ymm6, %ymm4, %ymm4	/* acc += product */
	lea	(%r8,%r15,8), %r8	/* advance C by one row (8*nl) */
	add	$1, %rdx
	jmp	.Lp2_kvec
.Lp2_kvec_done:
	vmovupd	%ymm4, (%r9,%rcx,8)	/* store D[i][jb..jb+3] */
	add	$4, %rcx
	jmp	.Lp2_jvec
.Lp2_jvec_done:

	/* ---- scalar remainder pass: columns jb in [nl4, nl) ---- */
.Lp2_jscal:
	cmp	%r15, %rcx		/* jb < nl ? */
	jge	.Lp2_jscal_done
	vmovsd	(%r9,%rcx,8), %xmm4	/* acc = D[i][jb] */
	vmulsd	%xmm1, %xmm4, %xmm4	/* acc *= beta */
	lea	(%r11,%rcx,8), %r8	/* r8 = &C[0][jb] */
	xor	%edx, %edx		/* k = 0 */
.Lp2_kscal:
	cmp	%r13, %rdx		/* k < nj ? */
	jge	.Lp2_kscal_done
	vmovsd	(%rax,%rdx,8), %xmm5	/* tmp[i][k] */
	vmulsd	(%r8), %xmm5, %xmm6	/* tmp[i][k] * C[k][jb] */
	vaddsd	%xmm6, %xmm4, %xmm4	/* acc += product */
	lea	(%r8,%r15,8), %r8	/* advance C by one row */
	add	$1, %rdx
	jmp	.Lp2_kscal
.Lp2_kscal_done:
	vmovsd	%xmm4, (%r9,%rcx,8)	/* store D[i][jb] */
	add	$1, %rcx
	jmp	.Lp2_jscal
.Lp2_jscal_done:

	add	$1, %rsi
	jmp	.Lp2_i
.Lp2_done:

	/* ================= epilogue ================= */
	vzeroupper
	add	$16, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
