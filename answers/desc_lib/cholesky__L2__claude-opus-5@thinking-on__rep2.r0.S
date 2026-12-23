/* call-id: 460793 */
/* Cholesky factorization: A = L*L^T, row-major, in-place (lower triangle).
 * long cholesky(long n, double *A)
 *   rdi = n, rsi = A
 * Returns 0 on success, or k+1 for the smallest k such that the leading
 * (k+1)x(k+1) submatrix is not positive definite.
 *
 * Cholesky-Banachiewicz (row by row):
 *   for i in 0..n-1:
 *     for j in 0..i:
 *       s = A[i][j] - sum_{k<j} L[i][k]*L[j][k]
 *       if i == j: if !(s > 0) return i+1 ; L[i][i] = sqrt(s)
 *       else:      L[i][j] = s / L[j][j]
 *
 * Uses SSE2/AVX only (no FMA, no AVX-512).
 */

	.text
	.globl	cholesky
	.type	cholesky, @function
cholesky:
	push	%rbx
	push	%r12
	push	%r13

	mov	%rdi, %rbx		/* n */
	mov	%rsi, %r12		/* A */
	test	%rbx, %rbx
	jle	.Lret0

	mov	%rbx, %r13
	shl	$3, %r13		/* row stride in bytes = n*8 */

	xor	%r8, %r8		/* i = 0 */
	mov	%r12, %r9		/* rowi = A + i*n*8 */

.Li_loop:
	xor	%r10, %r10		/* j = 0 */
	mov	%r12, %r11		/* rowj = A + j*n*8 */

.Lj_loop:
	/* ---- dot = sum_{k=0}^{j-1} rowi[k] * rowj[k] ---- */
	mov	%r10, %rcx		/* count = j */
	vxorpd	%xmm0, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	xor	%rax, %rax		/* k = 0 */

	mov	%rcx, %rdx
	and	$-8, %rdx		/* count rounded down to multiple of 8 */
	je	.Ldot4

.Ldot8:
	vmovupd	(%r9,%rax,8), %ymm2
	vmovupd	32(%r9,%rax,8), %ymm3
	vmovupd	(%r11,%rax,8), %ymm4
	vmovupd	32(%r11,%rax,8), %ymm5
	vmulpd	%ymm4, %ymm2, %ymm2
	vmulpd	%ymm5, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1
	add	$8, %rax
	cmp	%rdx, %rax
	jb	.Ldot8

.Ldot4:
	vaddpd	%ymm1, %ymm0, %ymm0
	mov	%rcx, %rdx
	and	$-4, %rdx
	cmp	%rdx, %rax
	jae	.Ldot_hsum
	vmovupd	(%r9,%rax,8), %ymm2
	vmovupd	(%r11,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	add	$4, %rax

.Ldot_hsum:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	cmp	%rcx, %rax
	jae	.Ldot_done
.Ldot_tail:
	vmovsd	(%r9,%rax,8), %xmm2
	vmulsd	(%r11,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	add	$1, %rax
	cmp	%rcx, %rax
	jb	.Ldot_tail

.Ldot_done:
	/* s = A[i][j] - dot */
	vmovsd	(%r9,%r10,8), %xmm3
	vsubsd	%xmm0, %xmm3, %xmm0

	cmp	%r8, %r10
	je	.Ldiag

	/* off-diagonal: L[i][j] = s / L[j][j] */
	vdivsd	(%r11,%r10,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%r10,8)
	jmp	.Lj_next

.Ldiag:
	vxorpd	%xmm1, %xmm1, %xmm1
	vcomisd	%xmm1, %xmm0		/* flags: s vs 0.0 */
	jbe	.Lfail			/* catches s <= 0 and unordered (NaN) */
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, (%r9,%r10,8)

.Lj_next:
	add	%r13, %r11
	add	$1, %r10
	cmp	%r8, %r10
	jbe	.Lj_loop

	add	%r13, %r9
	add	$1, %r8
	cmp	%rbx, %r8
	jb	.Li_loop

.Lret0:
	xor	%eax, %eax
	jmp	.Lepi

.Lfail:
	lea	1(%r8), %rax

.Lepi:
	vzeroupper
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	cholesky, .-cholesky
	.section	.note.GNU-stack,"",@progbits
