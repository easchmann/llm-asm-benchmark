/* mm3: G = (A*B) * (C*D) */
	.text
	.globl mm3
	.type mm3, @function

mm3:
	/* Save callee-saved registers */
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$128, %rsp

	/* Arguments:
	   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
	   Stack args after pushes:
	   184(%rsp) = A, 192(%rsp) = B, 200(%rsp) = F,
	   208(%rsp) = C, 216(%rsp) = D, 224(%rsp) = G
	*/
	movq	%rdi, %r12		/* ni */
	movq	%rsi, %r13		/* nj */
	movq	%rdx, %r14		/* nk */
	movq	%rcx, %r15		/* nl */
	movq	%r8, %rbx		/* nm */
	movq	%r9, %rbp		/* E */

	/* Load pointer arguments into local stack slots */
	movq	184(%rsp), %rax
	movq	%rax, 0(%rsp)		/* A */
	movq	192(%rsp), %rax
	movq	%rax, 8(%rsp)		/* B */
	movq	200(%rsp), %rax
	movq	%rax, 16(%rsp)		/* F */
	movq	208(%rsp), %rax
	movq	%rax, 24(%rsp)		/* C */
	movq	216(%rsp), %rax
	movq	%rax, 32(%rsp)		/* D */
	movq	224(%rsp), %rax
	movq	%rax, 40(%rsp)		/* G */

	/* Precompute byte strides */
	movq	%r14, %rax
	imulq	$8, %rax
	movq	%rax, 48(%rsp)		/* stride_A = nk*8 */

	movq	%r13, %rax
	imulq	$8, %rax
	movq	%rax, 56(%rsp)		/* stride_B = nj*8 (also stride_E) */

	movq	%rbx, %rax
	imulq	$8, %rax
	movq	%rax, 64(%rsp)		/* stride_C = nm*8 */

	movq	%r15, %rax
	imulq	$8, %rax
	movq	%rax, 72(%rsp)		/* stride_D = nl*8 (also stride_F, stride_G) */

	/* Zero out E, F, G */
	/* Zero E: count = ni * nj */
	movq	%r12, %rax
	imulq	%r13, %rax
	movq	%rax, %rcx
	movq	%rbp, %rdi
	vxorps	%ymm0, %ymm0, %ymm0
	movq	%rcx, %rsi
	shrq	$2, %rsi
	testq	%rsi, %rsi
	jz	.LzeroE_tail
.LzeroE_vec:
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	decq	%rsi
	jnz	.LzeroE_vec
.LzeroE_tail:
	andq	$3, %rcx
.LzeroE_scalar:
	testq	%rcx, %rcx
	jz	.LzeroE_done
	movsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jmp	.LzeroE_scalar
.LzeroE_done:

	/* Zero F: count = nj * nl */
	movq	%r13, %rax
	imulq	%r15, %rax
	movq	%rax, %rcx
	movq	16(%rsp), %rdi
	movq	%rcx, %rsi
	shrq	$2, %rsi
	testq	%rsi, %rsi
	jz	.LzeroF_tail
.LzeroF_vec:
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	decq	%rsi
	jnz	.LzeroF_vec
.LzeroF_tail:
	andq	$3, %rcx
.LzeroF_scalar:
	testq	%rcx, %rcx
	jz	.LzeroF_done
	movsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jmp	.LzeroF_scalar
.LzeroF_done:

	/* Zero G: count = ni * nl */
	movq	%r12, %rax
	imulq	%r15, %rax
	movq	%rax, %rcx
	movq	40(%rsp), %rdi
	movq	%rcx, %rsi
	shrq	$2, %rsi
	testq	%rsi, %rsi
	jz	.LzeroG_tail
.LzeroG_vec:
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	decq	%rsi
	jnz	.LzeroG_vec
.LzeroG_tail:
	andq	$3, %rcx
.LzeroG_scalar:
	testq	%rcx, %rcx
	jz	.LzeroG_done
	movsd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jmp	.LzeroG_scalar
.LzeroG_done:

	/* Compute E = A * B */
	movq	0(%rsp), %rsi		/* A */
	movq	8(%rsp), %rdx		/* B */
	movq	%rbp, %rdi		/* E */

	xorq	%r8, %r8		/* i = 0 */
.LE_i_loop:
	cmpq	%r12, %r8
	jge	.LE_done

	/* rowE = E + i*nj*8, rowA = A + i*nk*8 */
	movq	%r8, %rax
	imulq	%r13, %rax
	leaq	(%rbp,%rax,8), %r10	/* rowE */

	movq	%r8, %rax
	imulq	%r14, %rax
	leaq	(%rsi,%rax,8), %r11	/* rowA */

	xorq	%r9, %r9		/* k = 0 */
.LE_k_loop:
	cmpq	%r14, %r9
	jge	.LE_next_i

	/* alpha = rowA[k] */
	movsd	(%r11,%r9,8), %xmm1
	vbroadcastsd	%xmm1, %ymm1

	/* rowB = B + k*nj*8 */
	movq	%r9, %rax
	imulq	%r13, %rax
	shlq	$3, %rax
	addq	%rdx, %rax
	movq	%rax, %rcx		/* rowB */

	/* inner loop over j (vector + scalar) */
	movq	%r13, %rdi
	shrq	$2, %rdi		/* nj/4 chunks */
	xorq	%rax, %rax		/* j = 0 */

	testq	%rdi, %rdi
	jz	.LE_scalar_tail

.LE_vec_loop:
	vmovupd	(%r10,%rax,8), %ymm0	/* E[i][j..j+3] */
	vmovupd	(%rcx,%rax,8), %ymm2	/* B[k][j..j+3] */
	vmulpd	%ymm2, %ymm1, %ymm3	/* alpha * B */
	vaddpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10,%rax,8)
	addq	$4, %rax
	decq	%rdi
	jnz	.LE_vec_loop

.LE_scalar_tail:
	cmpq	%r13, %rax
	jge	.LE_k_done
.LE_scalar_loop:
	movsd	(%rcx,%rax,8), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	(%r10,%rax,8), %xmm3
	addsd	%xmm2, %xmm3
	movsd	%xmm3, (%r10,%rax,8)
	incq	%rax
	cmpq	%r13, %rax
	jl	.LE_scalar_loop

.LE_k_done:
	incq	%r9
	jmp	.LE_k_loop

.LE_next_i:
	incq	%r8
	jmp	.LE_i_loop
.LE_done:

	/* Compute F = C * D */
	movq	24(%rsp), %rsi		/* C */
	movq	32(%rsp), %rdx		/* D */
	movq	16(%rsp), %rdi		/* F */

	xorq	%r8, %r8		/* i = 0 */
.LF_i_loop:
	cmpq	%r13, %r8		/* nj */
	jge	.LF_done

	/* rowF = F + i*nl*8, rowC = C + i*nm*8 */
	movq	%r8, %rax
	imulq	%r15, %rax
	leaq	(%rdi,%rax,8), %r10	/* rowF */

	movq	%r8, %rax
	imulq	%rbx, %rax
	leaq	(%rsi,%rax,8), %r11	/* rowC */

	xorq	%r9, %r9		/* k = 0 */
.LF_k_loop:
	cmpq	%rbx, %r9
	jge	.LF_next_i

	/* alpha = rowC[k] */
	movsd	(%r11,%r9,8), %xmm1
	vbroadcastsd	%xmm1, %ymm1

	/* rowD = D + k*nl*8 */
	movq	%r9, %rax
	imulq	%r15, %rax
	shlq	$3, %rax
	addq	%rdx, %rax
	movq	%rax, %rcx		/* rowD */

	/* inner loop over l */
	movq	%r15, %rdi
	shrq	$2, %rdi
	xorq	%rax, %rax

	testq	%rdi, %rdi
	jz	.LF_scalar_tail

.LF_vec_loop:
	vmovupd	(%r10,%rax,8), %ymm0	/* F[i][l..l+3] */
	vmovupd	(%rcx,%rax,8), %ymm2	/* D[k][l..l+3] */
	vmulpd	%ymm2, %ymm1, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10,%rax,8)
	addq	$4, %rax
	decq	%rdi
	jnz	.LF_vec_loop

.LF_scalar_tail:
	cmpq	%r15, %rax
	jge	.LF_k_done
.LF_scalar_loop:
	movsd	(%rcx,%rax,8), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	(%r10,%rax,8), %xmm3
	addsd	%xmm2, %xmm3
	movsd	%xmm3, (%r10,%rax,8)
	incq	%rax
	cmpq	%r15, %rax
	jl	.LF_scalar_loop

.LF_k_done:
	incq	%r9
	jmp	.LF_k_loop

.LF_next_i:
	incq	%r8
	jmp	.LF_i_loop
.LF_done:

	/* Compute G = E * F */
	movq	%rbp, %rsi		/* E */
	movq	16(%rsp), %rdx		/* F */
	movq	40(%rsp), %rdi		/* G */

	xorq	%r8, %r8		/* i = 0 */
.LG_i_loop:
	cmpq	%r12, %r8
	jge	.LG_done

	/* rowG = G + i*nl*8, rowE = E + i*nj*8 */
	movq	%r8, %rax
	imulq	%r15, %rax
	leaq	(%rdi,%rax,8), %r10	/* rowG */

	movq	%r8, %rax
	imulq	%r13, %rax
	leaq	(%rsi,%rax,8), %r11	/* rowE */

	xorq	%r9, %r9		/* j = 0 */
.LG_j_loop:
	cmpq	%r13, %r9
	jge	.LG_next_i

	/* alpha = rowE[j] */
	movsd	(%r11,%r9,8), %xmm1
	vbroadcastsd	%xmm1, %ymm1

	/* rowF = F + j*nl*8 */
	movq	%r9, %rax
	imulq	%r15, %rax
	shlq	$3, %rax
	addq	%rdx, %rax
	movq	%rax, %rcx		/* rowF */

	/* inner loop over l */
	movq	%r15, %rdi
	shrq	$2, %rdi
	xorq	%rax, %rax

	testq	%rdi, %rdi
	jz	.LG_scalar_tail

.LG_vec_loop:
	vmovupd	(%r10,%rax,8), %ymm0	/* G[i][l..l+3] */
	vmovupd	(%rcx,%rax,8), %ymm2	/* F[j][l..l+3] */
	vmulpd	%ymm2, %ymm1, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10,%rax,8)
	addq	$4, %rax
	decq	%rdi
	jnz	.LG_vec_loop

.LG_scalar_tail:
	cmpq	%r15, %rax
	jge	.LG_j_done
.LG_scalar_loop:
	movsd	(%rcx,%rax,8), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	(%r10,%rax,8), %xmm3
	addsd	%xmm2, %xmm3
	movsd	%xmm3, (%r10,%rax,8)
	incq	%rax
	cmpq	%r15, %rax
	jl	.LG_scalar_loop

.LG_j_done:
	incq	%r9
	jmp	.LG_j_loop

.LG_next_i:
	incq	%r8
	jmp	.LG_i_loop
.LG_done:

	/* Cleanup */
	vzeroupper
	addq	$128, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm3, .-mm3
	.section	.note.GNU-stack,"",@progbits
