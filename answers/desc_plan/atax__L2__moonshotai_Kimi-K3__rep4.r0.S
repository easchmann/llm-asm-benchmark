	.text
	.globl	atax
	.type	atax, @function

/* void atax(long m, long n, const double *A, const double *x,
 *           double *y, double *tmp)
 *
 *   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
 *
 * Computes y = A^T (A x), with tmp = A x as scratch.
 *
 * Callee-saved usage:
 *   rbx = A base, r12 = y base, r13 = tmp base
 * Derived constants:
 *   r10 = 8*n           (row stride / full row length in bytes)
 *   r11 = r10 & -32     (bytes covered by 4-wide vector loops)
 */
atax:
	push	%rbx
	push	%r12
	push	%r13

	mov	%rdx, %rbx		/* rbx = A */
	mov	%r8, %r12		/* r12 = y */
	mov	%r9, %r13		/* r13 = tmp */

	lea	(,%rsi,8), %r10		/* r10 = 8*n */
	mov	%r10, %r11
	and	$-32, %r11		/* r11 = 8*(n & ~3) */

/* ---------------- Phase 1: tmp[i] = sum_j A[i*n+j]*x[j] ---------------- */
	mov	%rdi, %rdx		/* row counter = m */
	test	%rdx, %rdx
	jz	.Ldone			/* defensive; contract says m >= 1 */
	mov	%rbx, %r8		/* r8 = current A row */
	mov	%r13, %r9		/* r9 = current tmp element */
.Lp1_row:
	vxorpd	%ymm0, %ymm0, %ymm0	/* vector accumulator = 0 */
	xor	%eax, %eax		/* rax = byte offset in row */
	cmp	%r11, %rax
	jae	.Lp1_reduce
.Lp1_vec:
	vmovupd	(%r8,%rax), %ymm1	/* A[i][j..j+3] */
	vmovupd	(%rcx,%rax), %ymm2	/* x[j..j+3] */
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	add	$32, %rax
	cmp	%r11, %rax
	jb	.Lp1_vec
.Lp1_reduce:
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	/* xmm0 = horizontal sum */
	cmp	%r10, %rax
	jae	.Lp1_store
.Lp1_tail:				/* remaining n%4 elements */
	vmovsd	(%r8,%rax), %xmm1
	vmulsd	(%rcx,%rax), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	add	$8, %rax
	cmp	%r10, %rax
	jb	.Lp1_tail
.Lp1_store:
	vmovsd	%xmm0, (%r9)		/* tmp[i] */
	add	%r10, %r8
	add	$8, %r9
	dec	%rdx
	jnz	.Lp1_row

/* ---------------- Phase 2a: y[j] = A[0*n+j] * tmp[0] ---------------- */
	vbroadcastsd	(%r13), %ymm3	/* ymm3 = tmp[0] in all lanes */
	xor	%eax, %eax
	cmp	%r11, %rax
	jae	.Lp2a_tail
.Lp2a_vec:
	vmovupd	(%rbx,%rax), %ymm1
	vmulpd	%ymm3, %ymm1, %ymm1
	vmovupd	%ymm1, (%r12,%rax)
	add	$32, %rax
	cmp	%r11, %rax
	jb	.Lp2a_vec
.Lp2a_tail:
	cmp	%r10, %rax
	jae	.Lp2b_setup
.Lp2a_tail_loop:
	vmovsd	(%rbx,%rax), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vmovsd	%xmm1, (%r12,%rax)
	add	$8, %rax
	cmp	%r10, %rax
	jb	.Lp2a_tail_loop

/* ------------- Phase 2b: y[j] += A[i*n+j] * tmp[i], i = 1..m-1 -------- */
.Lp2b_setup:
	lea	-1(%rdi), %rdx		/* rows remaining = m-1 */
	test	%rdx, %rdx
	jle	.Ldone			/* m == 1: nothing left */
	lea	(%rbx,%r10), %r8	/* r8 = A row 1 */
	lea	8(%r13), %r9		/* r9 = &tmp[1] */
.Lp2b_row:
	vbroadcastsd	(%r9), %ymm3	/* ymm3 = tmp[i] in all lanes */
	xor	%eax, %eax
	cmp	%r11, %rax
	jae	.Lp2b_tail
.Lp2b_vec:
	vmovupd	(%r8,%rax), %ymm1	/* A[i][j..j+3] */
	vmovupd	(%r12,%rax), %ymm2	/* y[j..j+3] */
	vmulpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r12,%rax)
	add	$32, %rax
	cmp	%r11, %rax
	jb	.Lp2b_vec
.Lp2b_tail:
	cmp	%r10, %rax
	jae	.Lp2b_next
.Lp2b_tail_loop:			/* remaining n%4 elements */
	vmovsd	(%r8,%rax), %xmm1
	vmulsd	%xmm3, %xmm1, %xmm1
	vaddsd	(%r12,%rax), %xmm1, %xmm1
	vmovsd	%xmm1, (%r12,%rax)
	add	$8, %rax
	cmp	%r10, %rax
	jb	.Lp2b_tail_loop
.Lp2b_next:
	add	%r10, %r8
	add	$8, %r9
	dec	%rdx
	jnz	.Lp2b_row

.Ldone:
	vzeroupper
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	atax, .-atax

	.section	.note.GNU-stack,"",@progbits
