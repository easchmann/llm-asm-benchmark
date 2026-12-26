/* trmm: B = alpha * A^T * B
 *   A: m x m unit lower triangular (row-major), only strictly lower part used
 *   B: m x n (row-major), overwritten in place
 *
 * Result row i:  B[i,:] = alpha * ( B[i,:] + sum_{k=i+1}^{m-1} A[k,i] * B[k,:] )
 *
 * Destination rows i are processed in ASCENDING order.  Since row i only
 * reads rows k > i (which have not been overwritten yet), the in-place
 * update is correct.
 *
 * System V ABI:
 *   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 */
	.text
	.globl	trmm
	.type	trmm, @function
trmm:
	pushq	%rbx
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %r13
	shlq	$3, %r13		/* r13 = n*8 (byte stride of a B row) */
	movq	%rdi, %r14
	shlq	$3, %r14		/* r14 = m*8 (byte stride of an A row) */
	movq	%rsi, %r15
	andq	$-4, %r15		/* r15 = largest multiple of 4 <= n */

	vbroadcastsd %xmm0, %ymm4	/* ymm4 = [alpha,alpha,alpha,alpha] */

	movq	%rcx, %r11		/* r11 = &B[i][0] */
	xorq	%r8, %r8		/* i = 0 */

.Louter:
	cmpq	%r8, %rdi		/* m - i */
	jle	.Ldone			/* if i >= m, finished */

	/* -------- vector part: columns j in blocks of 4 -------- */
	xorq	%r10, %r10		/* j = 0 */
.Lvecj:
	cmpq	%r10, %r15		/* nvec - j */
	jle	.Ltail			/* if j >= nvec, do scalar tail */

	vmovupd	(%r11,%r10,8), %ymm1	/* acc = B[i][j..j+3] */

	leaq	1(%r8), %r9		/* k = i+1 */
	movq	%r9, %rax
	imulq	%r14, %rax		/* (i+1)*m*8 */
	addq	%rdx, %rax
	leaq	(%rax,%r8,8), %rax	/* rax = &A[k][i] */
	leaq	(%r11,%r13), %rbx
	leaq	(%rbx,%r10,8), %rbx	/* rbx = &B[k][j] */
.Lkv:
	cmpq	%r9, %rdi		/* m - k */
	jle	.Lkvdone		/* if k >= m, inner loop done */
	vbroadcastsd (%rax), %ymm2	/* broadcast A[k][i] */
	vmovupd	(%rbx), %ymm3		/* B[k][j..j+3] */
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1	/* acc += A[k][i] * B[k][:] */
	addq	%r14, %rax		/* next A row */
	addq	%r13, %rbx		/* next B row */
	incq	%r9
	jmp	.Lkv
.Lkvdone:
	vmulpd	%ymm4, %ymm1, %ymm1	/* acc *= alpha */
	vmovupd	%ymm1, (%r11,%r10,8)	/* store B[i][j..j+3] */
	addq	$4, %r10
	jmp	.Lvecj

	/* -------- scalar tail: remaining columns -------- */
.Ltail:
	cmpq	%r10, %rsi		/* n - j */
	jle	.Lnexti			/* if j >= n, row done */

	vmovsd	(%r11,%r10,8), %xmm1	/* acc = B[i][j] */

	leaq	1(%r8), %r9		/* k = i+1 */
	movq	%r9, %rax
	imulq	%r14, %rax
	addq	%rdx, %rax
	leaq	(%rax,%r8,8), %rax	/* rax = &A[k][i] */
	leaq	(%r11,%r13), %rbx
	leaq	(%rbx,%r10,8), %rbx	/* rbx = &B[k][j] */
.Lks:
	cmpq	%r9, %rdi		/* m - k */
	jle	.Lksdone
	vmovsd	(%rax), %xmm2		/* A[k][i] */
	vmulsd	(%rbx), %xmm2, %xmm2	/* A[k][i] * B[k][j] */
	vaddsd	%xmm2, %xmm1, %xmm1
	addq	%r14, %rax
	addq	%r13, %rbx
	incq	%r9
	jmp	.Lks
.Lksdone:
	vmulsd	%xmm0, %xmm1, %xmm1	/* acc *= alpha */
	vmovsd	%xmm1, (%r11,%r10,8)
	incq	%r10
	jmp	.Ltail

.Lnexti:
	addq	%r13, %r11		/* advance to next B row */
	incq	%r8
	jmp	.Louter

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%rbx
	ret
	.size	trmm, .-trmm
	.section .note.GNU-stack,"",@progbits
