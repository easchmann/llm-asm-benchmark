	.text
	.globl	mm2
	.type	mm2, @function

/* void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D)
 *
 * SysV: ni=rdi nj=rsi nk=rdx nl=rcx alpha=xmm0 beta=xmm1
 *       tmp=r8 A=r9  B=8(%rsp) C=16(%rsp) D=24(%rsp) at entry
 *
 * Computes tmp = alpha * A * B, then D = tmp * C + beta * D.
 */
mm2:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$24, %rsp

	mov	80(%rsp), %r10		/* B  */
	mov	88(%rsp), %r11		/* C  */
	mov	96(%rsp), %rbx		/* D  */

	/* vector loop bounds (rounded down to multiple of 4) */
	mov	%rsi, %rax
	and	$-4, %rax
	mov	%rax, (%rsp)		/* nj & -4 */
	mov	%rcx, %rax
	and	$-4, %rax
	mov	%rax, 8(%rsp)		/* nl & -4 */

	vbroadcastsd	%xmm1, %ymm1	/* beta splat (xmm1 low lane keeps beta) */

	/* ---------- phase 1: tmp = alpha * A * B ---------- */
	xor	%r12d, %r12d		/* i = 0 */
.Lp1_i:
	cmp	%rdi, %r12
	jge	.Lp1_done

	mov	%r12, %rax
	imul	%rdx, %rax
	lea	(%r9,%rax,8), %r13	/* Arow  = A   + i*nk */

	mov	%r12, %rax
	imul	%rsi, %rax
	lea	(%r8,%rax,8), %r14	/* tmpRow = tmp + i*nj */

	/* zero tmpRow[0..nj) */
	vxorpd	%ymm2, %ymm2, %ymm2
	xor	%eax, %eax		/* j = 0 */
.Lp1_zv:
	cmp	(%rsp), %rax
	jge	.Lp1_zs
	vmovupd	%ymm2, (%r14,%rax,8)
	add	$4, %rax
	jmp	.Lp1_zv
.Lp1_zs:
	cmp	%rsi, %rax
	jge	.Lp1_zd
	vmovsd	%xmm2, (%r14,%rax,8)
	add	$1, %rax
	jmp	.Lp1_zs
.Lp1_zd:

	xor	%ebp, %ebp		/* k = 0 */
	mov	%r10, %r15		/* Brow = B */
.Lp1_k:
	cmp	%rdx, %rbp
	jge	.Lp1_inext

	vmovsd	(%r13,%rbp,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3	/* a = alpha * A[i][k] */
	vbroadcastsd	%xmm3, %ymm3

	xor	%eax, %eax		/* j = 0 */
.Lp1_jv:
	cmp	(%rsp), %rax
	jge	.Lp1_js
	vmovupd	(%r15,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	(%r14,%rax,8), %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r14,%rax,8)
	add	$4, %rax
	jmp	.Lp1_jv
.Lp1_js:
	cmp	%rsi, %rax
	jge	.Lp1_jd
	vmovsd	(%r15,%rax,8), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vmovsd	(%r14,%rax,8), %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r14,%rax,8)
	add	$1, %rax
	jmp	.Lp1_js
.Lp1_jd:
	lea	(,%rsi,8), %rax
	add	%rax, %r15		/* Brow += nj */
	inc	%rbp
	jmp	.Lp1_k
.Lp1_inext:
	inc	%r12
	jmp	.Lp1_i
.Lp1_done:

	/* ---------- phase 2: D = tmp * C + beta * D ---------- */
	xor	%r12d, %r12d		/* i = 0 */
.Lp2_i:
	cmp	%rdi, %r12
	jge	.Lp2_done

	mov	%r12, %rax
	imul	%rsi, %rax
	lea	(%r8,%rax,8), %r14	/* tmpRow = tmp + i*nj */

	mov	%r12, %rax
	imul	%rcx, %rax
	lea	(%rbx,%rax,8), %r13	/* Drow = D + i*nl */

	/* Drow[0..nl) *= beta */
	xor	%eax, %eax		/* l = 0 */
.Lp2_sv:
	cmp	8(%rsp), %rax
	jge	.Lp2_ss
	vmovupd	(%r13,%rax,8), %ymm4
	vmulpd	%ymm1, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	add	$4, %rax
	jmp	.Lp2_sv
.Lp2_ss:
	cmp	%rcx, %rax
	jge	.Lp2_sd
	vmovsd	(%r13,%rax,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	add	$1, %rax
	jmp	.Lp2_ss
.Lp2_sd:

	xor	%ebp, %ebp		/* j = 0 */
	mov	%r11, %r15		/* Crow = C */
.Lp2_j:
	cmp	%rsi, %rbp
	jge	.Lp2_inext

	vmovsd	(%r14,%rbp,8), %xmm3	/* t = tmp[i][j] */
	vbroadcastsd	%xmm3, %ymm3

	xor	%eax, %eax		/* l = 0 */
.Lp2_lv:
	cmp	8(%rsp), %rax
	jge	.Lp2_ls
	vmovupd	(%r15,%rax,8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vmovupd	(%r13,%rax,8), %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	add	$4, %rax
	jmp	.Lp2_lv
.Lp2_ls:
	cmp	%rcx, %rax
	jge	.Lp2_ld
	vmovsd	(%r15,%rax,8), %xmm4
	vmulsd	%xmm3, %xmm4, %xmm4
	vmovsd	(%r13,%rax,8), %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	add	$1, %rax
	jmp	.Lp2_ls
.Lp2_ld:
	lea	(,%rcx,8), %rax
	add	%rax, %r15		/* Crow += nl */
	inc	%rbp
	jmp	.Lp2_j
.Lp2_inext:
	inc	%r12
	jmp	.Lp2_i
.Lp2_done:

	vzeroupper
	add	$24, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	mm2, .-mm2

	.section	.note.GNU-stack,"",@progbits
