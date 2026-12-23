/* mm2: tmp = alpha*A*B ; D = beta*D + tmp*C
 *
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * System V AMD64:
 *   rdi = ni, rsi = nj, rdx = nk, rcx = nl
 *   xmm0 = alpha, xmm1 = beta
 *   r8 = tmp, r9 = A
 *   [rsp+8] = B, [rsp+16] = C, [rsp+24] = D  (at entry)
 */
	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	/* after 6 pushes, stack args shifted by 48 */
	mov	56(%rsp), %r12		/* r12 = B */
	mov	64(%rsp), %r13		/* r13 = C */
	mov	72(%rsp), %r14		/* r14 = D */

	vbroadcastsd	%xmm0, %ymm0	/* ymm0 = alpha x4 (xmm0 low = alpha) */
	vbroadcastsd	%xmm1, %ymm5	/* ymm5 = beta  x4 (xmm5 low = beta)  */

/* ------------------------------------------------------------------ */
/* Phase 1: tmp[i][j] = sum_k alpha*A[i][k]*B[k][j]                    */
/* ------------------------------------------------------------------ */
	xor	%r15d, %r15d		/* i = 0 */
.Lp1_i:
	cmp	%rdi, %r15
	jge	.Lp1_done

	/* r10 = tmp row = tmp + i*nj */
	mov	%r15, %rax
	imul	%rsi, %rax
	lea	(%r8,%rax,8), %r10

	/* zero tmp row */
	xor	%ebx, %ebx		/* j = 0 */
	vxorpd	%ymm2, %ymm2, %ymm2
.Lp1_z4:
	mov	%rsi, %rax
	sub	%rbx, %rax
	cmp	$4, %rax
	jl	.Lp1_z1
	vmovupd	%ymm2, (%r10,%rbx,8)
	add	$4, %rbx
	jmp	.Lp1_z4
.Lp1_z1:
	cmp	%rsi, %rbx
	jge	.Lp1_zd
	movq	$0, (%r10,%rbx,8)
	add	$1, %rbx
	jmp	.Lp1_z1
.Lp1_zd:

	xor	%ebx, %ebx		/* k = 0 */
.Lp1_k:
	cmp	%rdx, %rbx
	jge	.Lp1_kd

	/* xmm1 = a = alpha * A[i*nk + k] */
	mov	%r15, %rax
	imul	%rdx, %rax
	add	%rbx, %rax
	vmovsd	(%r9,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vbroadcastsd	%xmm1, %ymm1	/* ymm1 = a x4 */

	/* r11 = B row = B + k*nj */
	mov	%rbx, %rax
	imul	%rsi, %rax
	lea	(%r12,%rax,8), %r11

	xor	%ebp, %ebp		/* j = 0 */
	.p2align 4
.Lp1_j8:
	mov	%rsi, %rax
	sub	%rbp, %rax
	cmp	$8, %rax
	jl	.Lp1_j4
	vmovupd	(%r11,%rbp,8), %ymm2
	vmovupd	32(%r11,%rbp,8), %ymm3
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	(%r10,%rbp,8), %ymm2, %ymm2
	vaddpd	32(%r10,%rbp,8), %ymm3, %ymm3
	vmovupd	%ymm2, (%r10,%rbp,8)
	vmovupd	%ymm3, 32(%r10,%rbp,8)
	add	$8, %rbp
	jmp	.Lp1_j8
.Lp1_j4:
	cmp	$4, %rax
	jl	.Lp1_j1
	vmovupd	(%r11,%rbp,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r10,%rbp,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r10,%rbp,8)
	add	$4, %rbp
.Lp1_j1:
	cmp	%rsi, %rbp
	jge	.Lp1_jd
	vmovsd	(%r11,%rbp,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r10,%rbp,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r10,%rbp,8)
	add	$1, %rbp
	jmp	.Lp1_j1
.Lp1_jd:
	add	$1, %rbx
	jmp	.Lp1_k
.Lp1_kd:
	add	$1, %r15
	jmp	.Lp1_i
.Lp1_done:

/* ------------------------------------------------------------------ */
/* Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]           */
/* ------------------------------------------------------------------ */
	xor	%r15d, %r15d		/* i = 0 */
.Lp2_i:
	cmp	%rdi, %r15
	jge	.Lp2_done

	/* r10 = D row = D + i*nl ; r9 = tmp row = tmp + i*nj (A no longer needed) */
	mov	%r15, %rax
	imul	%rcx, %rax
	lea	(%r14,%rax,8), %r10
	mov	%r15, %rax
	imul	%rsi, %rax
	lea	(%r8,%rax,8), %r9

	/* D row *= beta */
	xor	%ebx, %ebx		/* j = 0 */
.Lp2_s4:
	mov	%rcx, %rax
	sub	%rbx, %rax
	cmp	$4, %rax
	jl	.Lp2_s1
	vmulpd	(%r10,%rbx,8), %ymm5, %ymm2
	vmovupd	%ymm2, (%r10,%rbx,8)
	add	$4, %rbx
	jmp	.Lp2_s4
.Lp2_s1:
	cmp	%rcx, %rbx
	jge	.Lp2_sd
	vmulsd	(%r10,%rbx,8), %xmm5, %xmm2
	vmovsd	%xmm2, (%r10,%rbx,8)
	add	$1, %rbx
	jmp	.Lp2_s1
.Lp2_sd:

	xor	%ebx, %ebx		/* k = 0 */
.Lp2_k:
	cmp	%rsi, %rbx
	jge	.Lp2_kd

	/* ymm1 = t = tmp[i*nj + k] (x4) */
	vbroadcastsd	(%r9,%rbx,8), %ymm1

	/* r11 = C row = C + k*nl */
	mov	%rbx, %rax
	imul	%rcx, %rax
	lea	(%r13,%rax,8), %r11

	xor	%ebp, %ebp		/* j = 0 */
	.p2align 4
.Lp2_j8:
	mov	%rcx, %rax
	sub	%rbp, %rax
	cmp	$8, %rax
	jl	.Lp2_j4
	vmovupd	(%r11,%rbp,8), %ymm2
	vmovupd	32(%r11,%rbp,8), %ymm3
	vmulpd	%ymm1, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	(%r10,%rbp,8), %ymm2, %ymm2
	vaddpd	32(%r10,%rbp,8), %ymm3, %ymm3
	vmovupd	%ymm2, (%r10,%rbp,8)
	vmovupd	%ymm3, 32(%r10,%rbp,8)
	add	$8, %rbp
	jmp	.Lp2_j8
.Lp2_j4:
	cmp	$4, %rax
	jl	.Lp2_j1
	vmovupd	(%r11,%rbp,8), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	(%r10,%rbp,8), %ymm2, %ymm2
	vmovupd	%ymm2, (%r10,%rbp,8)
	add	$4, %rbp
.Lp2_j1:
	cmp	%rcx, %rbp
	jge	.Lp2_jd
	vmovsd	(%r11,%rbp,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r10,%rbp,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r10,%rbp,8)
	add	$1, %rbp
	jmp	.Lp2_j1
.Lp2_jd:
	add	$1, %rbx
	jmp	.Lp2_k
.Lp2_kd:
	add	$1, %r15
	jmp	.Lp2_i
.Lp2_done:

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
