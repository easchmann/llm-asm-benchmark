	.text
	.globl	trmm
	.type	trmm, @function

/* void trmm(long m, long n, double alpha, const double *A, double *B)
   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
   B := alpha * A^T * B,  A unit lower triangular (m x m), B is m x n
   B[i][j] = alpha*(B[i][j] + sum_{k=i+1}^{m-1} A[k][i]*B[k][j])
*/

trmm:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	test	%rdi, %rdi
	jle	.Ldone
	test	%rsi, %rsi
	jle	.Ldone

	/* broadcast alpha into ymm15 */
	vbroadcastsd	%xmm0, %ymm15

	mov	%rdi, %r8		/* m */
	mov	%rsi, %r9		/* n */
	mov	%rdx, %r10		/* A base */
	mov	%rcx, %r11		/* B base */

	mov	%r9, %r13
	shl	$3, %r13		/* row stride of B in bytes = n*8 */

	mov	%r8, %r14
	shl	$3, %r14		/* row stride of A in bytes = m*8 */

	xor	%rbx, %rbx		/* i = 0 */
	mov	%r11, %r15		/* Brow_i = B + i*n*8 */

.Lrow_loop:
	/* ---- inner over j in blocks ---- */
	xor	%r12, %r12		/* j = 0 */

	mov	%r9, %rax
	and	$-16, %rax		/* n16 = n & ~15 */
	test	%rax, %rax
	jz	.Lj8_check

.Lj16_loop:
	/* load 16 doubles of B[i][j..j+15] */
	lea	(%r15,%r12,8), %rdi	/* &B[i][j] */
	vmovupd	(%rdi), %ymm0
	vmovupd	32(%rdi), %ymm1
	vmovupd	64(%rdi), %ymm2
	vmovupd	96(%rdi), %ymm3

	/* k loop: k = i+1 .. m-1 */
	lea	1(%rbx), %rcx		/* k */
	cmp	%r8, %rcx
	jge	.Lj16_store

	/* pointers: Arow_k_i = A + (k*m + i)*8 ; Brow_k_j = B + (k*n + j)*8 */
	mov	%rcx, %rax
	imul	%r14, %rax		/* k*m*8 */
	lea	(%r10,%rax), %rsi
	lea	(%rsi,%rbx,8), %rsi	/* &A[k][i] */

	mov	%rcx, %rax
	imul	%r13, %rax		/* k*n*8 */
	lea	(%r11,%rax), %rdx
	lea	(%rdx,%r12,8), %rdx	/* &B[k][j] */

.Lj16_k:
	vbroadcastsd	(%rsi), %ymm4
	vmovupd	(%rdx), %ymm5
	vmovupd	32(%rdx), %ymm6
	vmovupd	64(%rdx), %ymm7
	vmovupd	96(%rdx), %ymm8
	vfmadd231pd	%ymm4, %ymm5, %ymm0
	vfmadd231pd	%ymm4, %ymm6, %ymm1
	vfmadd231pd	%ymm4, %ymm7, %ymm2
	vfmadd231pd	%ymm4, %ymm8, %ymm3
	add	%r14, %rsi
	add	%r13, %rdx
	inc	%rcx
	cmp	%r8, %rcx
	jl	.Lj16_k

.Lj16_store:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm3, %ymm3
	lea	(%r15,%r12,8), %rdi
	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm1, 32(%rdi)
	vmovupd	%ymm2, 64(%rdi)
	vmovupd	%ymm3, 96(%rdi)

	add	$16, %r12
	mov	%r9, %rax
	and	$-16, %rax
	cmp	%rax, %r12
	jl	.Lj16_loop

.Lj8_check:
	mov	%r9, %rax
	and	$-8, %rax		/* n8 */
	cmp	%rax, %r12
	jge	.Lj4_check

.Lj8_loop:
	lea	(%r15,%r12,8), %rdi
	vmovupd	(%rdi), %ymm0
	vmovupd	32(%rdi), %ymm1

	lea	1(%rbx), %rcx
	cmp	%r8, %rcx
	jge	.Lj8_store

	mov	%rcx, %rax
	imul	%r14, %rax
	lea	(%r10,%rax), %rsi
	lea	(%rsi,%rbx,8), %rsi

	mov	%rcx, %rax
	imul	%r13, %rax
	lea	(%r11,%rax), %rdx
	lea	(%rdx,%r12,8), %rdx

.Lj8_k:
	vbroadcastsd	(%rsi), %ymm4
	vmovupd	(%rdx), %ymm5
	vmovupd	32(%rdx), %ymm6
	vfmadd231pd	%ymm4, %ymm5, %ymm0
	vfmadd231pd	%ymm4, %ymm6, %ymm1
	add	%r14, %rsi
	add	%r13, %rdx
	inc	%rcx
	cmp	%r8, %rcx
	jl	.Lj8_k

.Lj8_store:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	lea	(%r15,%r12,8), %rdi
	vmovupd	%ymm0, (%rdi)
	vmovupd	%ymm1, 32(%rdi)

	add	$8, %r12

.Lj4_check:
	mov	%r9, %rax
	and	$-4, %rax		/* n4 */
	cmp	%rax, %r12
	jge	.Lj1_check

.Lj4_loop:
	lea	(%r15,%r12,8), %rdi
	vmovupd	(%rdi), %ymm0

	lea	1(%rbx), %rcx
	cmp	%r8, %rcx
	jge	.Lj4_store

	mov	%rcx, %rax
	imul	%r14, %rax
	lea	(%r10,%rax), %rsi
	lea	(%rsi,%rbx,8), %rsi

	mov	%rcx, %rax
	imul	%r13, %rax
	lea	(%r11,%rax), %rdx
	lea	(%rdx,%r12,8), %rdx

.Lj4_k:
	vbroadcastsd	(%rsi), %ymm4
	vmovupd	(%rdx), %ymm5
	vfmadd231pd	%ymm4, %ymm5, %ymm0
	add	%r14, %rsi
	add	%r13, %rdx
	inc	%rcx
	cmp	%r8, %rcx
	jl	.Lj4_k

.Lj4_store:
	vmulpd	%ymm15, %ymm0, %ymm0
	lea	(%r15,%r12,8), %rdi
	vmovupd	%ymm0, (%rdi)

	add	$4, %r12
	mov	%r9, %rax
	and	$-4, %rax
	cmp	%rax, %r12
	jl	.Lj4_loop

.Lj1_check:
	cmp	%r9, %r12
	jge	.Lrow_next

.Lj1_loop:
	lea	(%r15,%r12,8), %rdi
	vmovsd	(%rdi), %xmm0

	lea	1(%rbx), %rcx
	cmp	%r8, %rcx
	jge	.Lj1_store

	mov	%rcx, %rax
	imul	%r14, %rax
	lea	(%r10,%rax), %rsi
	lea	(%rsi,%rbx,8), %rsi

	mov	%rcx, %rax
	imul	%r13, %rax
	lea	(%r11,%rax), %rdx
	lea	(%rdx,%r12,8), %rdx

.Lj1_k:
	vmovsd	(%rsi), %xmm4
	vmovsd	(%rdx), %xmm5
	vfmadd231sd	%xmm4, %xmm5, %xmm0
	add	%r14, %rsi
	add	%r13, %rdx
	inc	%rcx
	cmp	%r8, %rcx
	jl	.Lj1_k

.Lj1_store:
	vmulsd	%xmm15, %xmm0, %xmm0
	lea	(%r15,%r12,8), %rdi
	vmovsd	%xmm0, (%rdi)

	inc	%r12
	cmp	%r9, %r12
	jl	.Lj1_loop

.Lrow_next:
	add	%r13, %r15		/* advance B row pointer */
	inc	%rbx
	cmp	%r8, %rbx
	jl	.Lrow_loop

	vzeroupper

.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
