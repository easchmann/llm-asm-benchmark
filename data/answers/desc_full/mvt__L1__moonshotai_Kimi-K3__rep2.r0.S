/* mvt: x1 += A*y_1 ; x2 += A^T*y_2
 *
 * void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * System V AMD64:
 *   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 */
	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	push	%rbx
	mov	%rdi, %rbx
	and	$-4, %rbx		/* rbx = n rounded down to multiple of 4 */

	/* ---------------------------------------------------------- */
	/* Part 1: x1[i] += sum_j A[i*n + j] * y_1[j]                 */
	/* ---------------------------------------------------------- */
	xor	%r10d, %r10d		/* r10 = i = 0 */
.Lp1_outer:
	cmp	%rdi, %r10
	jge	.Lp2_init

	mov	%r10, %rax
	imul	%rdi, %rax		/* rax = i*n */
	lea	(%r9,%rax,8), %r11	/* r11 = &A[i*n] */

	vxorpd	%ymm0, %ymm0, %ymm0	/* vector accumulator */
	xor	%eax, %eax		/* rax = j = 0 */
.Lp1_vec:
	cmp	%rbx, %rax
	jge	.Lp1_hsum
	vmovupd	(%r11,%rax,8), %ymm1
	vmulpd	(%rcx,%rax,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	add	$4, %rax
	jmp	.Lp1_vec
.Lp1_hsum:
	/* horizontal sum of ymm0 into xmm0 (low lane) */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Lp1_scalar:
	cmp	%rdi, %rax
	jge	.Lp1_store
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	(%rcx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	inc	%rax
	jmp	.Lp1_scalar
.Lp1_store:
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0	/* x1[i] += sum */
	vmovsd	%xmm0, (%rsi,%r10,8)
	inc	%r10
	jmp	.Lp1_outer

	/* ---------------------------------------------------------- */
	/* Part 2: x2[i] += sum_j A[j*n + i] * y_2[j]                 */
	/* done row-by-row: x2[0..n-1] += A[j][0..n-1] * y_2[j]       */
	/* ---------------------------------------------------------- */
.Lp2_init:
	xor	%r10d, %r10d		/* r10 = j = 0 */
.Lp2_outer:
	cmp	%rdi, %r10
	jge	.Ldone

	vbroadcastsd	(%r8,%r10,8), %ymm0	/* ymm0 = y_2[j] in all lanes */

	mov	%r10, %rax
	imul	%rdi, %rax		/* rax = j*n */
	lea	(%r9,%rax,8), %r11	/* r11 = &A[j*n] */

	xor	%eax, %eax		/* rax = i = 0 */
.Lp2_vec:
	cmp	%rbx, %rax
	jge	.Lp2_scalar
	vmovupd	(%r11,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rdx,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%rax,8)
	add	$4, %rax
	jmp	.Lp2_vec
.Lp2_scalar:
	cmp	%rdi, %rax
	jge	.Lp2_next
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1	/* xmm0 low lane holds y_2[j] */
	vaddsd	(%rdx,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rax,8)
	inc	%rax
	jmp	.Lp2_scalar
.Lp2_next:
	inc	%r10
	jmp	.Lp2_outer

.Ldone:
	vzeroupper
	pop	%rbx
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
