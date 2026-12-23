/* call-id: 087806 */
/* void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * B := alpha * A^T * B      with A unit lower triangular (m x m, row-major)
 *                            B is m x n row-major
 *
 * A^T is unit upper triangular, so
 *   result[i][j] = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i]*B[k][j] )
 *
 * Processing i in increasing order keeps rows k > i untouched when they are
 * needed, so the update can be done in place.
 */

	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	/* rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B */
	test	%rdi, %rdi
	jle	.Lret
	test	%rsi, %rsi
	jle	.Lret

	vbroadcastsd %xmm0, %ymm15	/* alpha in all lanes */

	mov	%rcx, %r13		/* r13 = &B[i][0], i = 0 */
	mov	%rdi, %r8		/* r8  = m */
	mov	%rsi, %r9		/* r9  = n */
	lea	0(,%rsi,8), %r10	/* r10 = n*8 (B row stride) */
	lea	0(,%rdi,8), %r11	/* r11 = m*8 (A row stride) */
	xor	%r12, %r12		/* r12 = i */

/* ---------------------------------------------------------------- i loop */
.Li_loop:
	/* r14 = number of k iterations = m - 1 - i */
	mov	%r8, %r14
	sub	%r12, %r14
	dec	%r14

	/* rax = &A[i+1][i] = A + (i+1)*m*8 + i*8 */
	mov	%r12, %rax
	inc	%rax
	imul	%r11, %rax
	add	%rdx, %rax
	lea	(%rax,%r12,8), %rax

	/* rbx = &B[i+1][0] */
	mov	%r13, %rbx
	add	%r10, %rbx

	xor	%rdi, %rdi		/* rdi = byte offset within row (j*8) */
	mov	%r9, %rsi		/* rsi = remaining columns */

/* ------------------------------------------------- 16 columns at a time */
.Lj16_test:
	cmp	$16, %rsi
	jb	.Lj4_test

	vmovupd	(%r13,%rdi), %ymm0
	vmovupd	32(%r13,%rdi), %ymm1
	vmovupd	64(%r13,%rdi), %ymm2
	vmovupd	96(%r13,%rdi), %ymm3

	mov	%r14, %rbp
	test	%rbp, %rbp
	jz	.Lj16_scale
	mov	%rax, %r15		/* running &A[k][i] */
	mov	%rbx, %rcx		/* running &B[k][0] */
	.align	16
.Lk16:
	vbroadcastsd (%r15), %ymm4
	vmulpd	(%rcx,%rdi), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	32(%rcx,%rdi), %ymm4, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	vmulpd	64(%rcx,%rdi), %ymm4, %ymm7
	vaddpd	%ymm7, %ymm2, %ymm2
	vmulpd	96(%rcx,%rdi), %ymm4, %ymm8
	vaddpd	%ymm8, %ymm3, %ymm3
	add	%r11, %r15
	add	%r10, %rcx
	dec	%rbp
	jnz	.Lk16
.Lj16_scale:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm3, %ymm3
	vmovupd	%ymm0, (%r13,%rdi)
	vmovupd	%ymm1, 32(%r13,%rdi)
	vmovupd	%ymm2, 64(%r13,%rdi)
	vmovupd	%ymm3, 96(%r13,%rdi)

	add	$128, %rdi
	sub	$16, %rsi
	jmp	.Lj16_test

/* -------------------------------------------------- 4 columns at a time */
.Lj4_test:
	cmp	$4, %rsi
	jb	.Lj1_test

	vmovupd	(%r13,%rdi), %ymm0
	mov	%r14, %rbp
	test	%rbp, %rbp
	jz	.Lj4_scale
	mov	%rax, %r15
	mov	%rbx, %rcx
	.align	16
.Lk4:
	vbroadcastsd (%r15), %ymm4
	vmulpd	(%rcx,%rdi), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	add	%r11, %r15
	add	%r10, %rcx
	dec	%rbp
	jnz	.Lk4
.Lj4_scale:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r13,%rdi)

	add	$32, %rdi
	sub	$4, %rsi
	jmp	.Lj4_test

/* ------------------------------------------------------ single columns */
.Lj1_test:
	test	%rsi, %rsi
	jz	.Lj_done

	vmovsd	(%r13,%rdi), %xmm0
	mov	%r14, %rbp
	test	%rbp, %rbp
	jz	.Lj1_scale
	mov	%rax, %r15
	mov	%rbx, %rcx
	.align	16
.Lk1:
	vmovsd	(%r15), %xmm4
	vmulsd	(%rcx,%rdi), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	add	%r11, %r15
	add	%r10, %rcx
	dec	%rbp
	jnz	.Lk1
.Lj1_scale:
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r13,%rdi)

	add	$8, %rdi
	dec	%rsi
	jmp	.Lj1_test

.Lj_done:
	add	%r10, %r13		/* advance to next B row */
	inc	%r12
	cmp	%r8, %r12
	jb	.Li_loop

	vzeroupper
.Lret:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
