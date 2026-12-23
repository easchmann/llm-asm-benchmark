/* gemver: A = A + u1 v1^T + u2 v2^T;  x = x + beta A^T y + z;  w = w + alpha A x
 *
 * System V AMD64:
 *   n = rdi, alpha = xmm0, beta = xmm1
 *   A = rsi, u1 = rdx, v1 = rcx, u2 = r8, v2 = r9
 *   w, x, y, z on the stack (8, 16, 24, 32 above rsp at entry)
 */
	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	48(%rsp), %r10		/* w  */
	movq	56(%rsp), %r11		/* x  */
	movq	64(%rsp), %rbx		/* y  */
	movq	72(%rsp), %r12		/* z  */

	movq	%rdi, %r15
	andq	$-4, %r15		/* r15 = n & -4 (vector bound) */

/* ---------------- Step 1: A = A + u1 v1^T + u2 v2^T ---------------- */
	movq	%rsi, %r13		/* r13 = current row of A */
	xorq	%r14, %r14		/* i = 0 */
.Ls1_row:
	cmpq	%rdi, %r14
	jge	.Ls1_done
	vbroadcastsd (%rdx,%r14,8), %ymm2	/* u1[i] */
	vbroadcastsd (%r8,%r14,8), %ymm3	/* u2[i] */
	xorq	%rax, %rax		/* j = 0 */
.Ls1_vec:
	cmpq	%r15, %rax
	jge	.Ls1_tail
	vmovupd	(%r13,%rax,8), %ymm4	/* A[i][j..j+3] */
	vmovupd	(%rcx,%rax,8), %ymm5	/* v1[j..j+3] */
	vmovupd	(%r9,%rax,8), %ymm6	/* v2[j..j+3] */
	vmulpd	%ymm5, %ymm2, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmulpd	%ymm6, %ymm3, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4
	vmovupd	%ymm4, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Ls1_vec
.Ls1_tail:
	cmpq	%rdi, %rax
	jge	.Ls1_next
	vmovsd	(%r13,%rax,8), %xmm4
	vmovsd	(%rcx,%rax,8), %xmm5
	vmulsd	%xmm5, %xmm2, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	(%r9,%rax,8), %xmm6
	vmulsd	%xmm6, %xmm3, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4
	vmovsd	%xmm4, (%r13,%rax,8)
	incq	%rax
	jmp	.Ls1_tail
.Ls1_next:
	leaq	(%r13,%rdi,8), %r13	/* next row: advance 8*n */
	incq	%r14
	jmp	.Ls1_row
.Ls1_done:

/* ---------------- Step 2: x = x + beta * A^T y ---------------- */
	movq	%rsi, %r13		/* reset row pointer */
	xorq	%r14, %r14		/* r = 0 */
.Ls2_row:
	cmpq	%rdi, %r14
	jge	.Ls2_done
	vmovsd	(%rbx,%r14,8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4	/* t = beta * y[r] */
	vbroadcastsd %xmm4, %ymm4
	xorq	%rax, %rax		/* c = 0 */
.Ls2_vec:
	cmpq	%r15, %rax
	jge	.Ls2_tail
	vmovupd	(%r11,%rax,8), %ymm5	/* x[c..c+3] */
	vmovupd	(%r13,%rax,8), %ymm6	/* A[r][c..c+3] */
	vmulpd	%ymm6, %ymm4, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vmovupd	%ymm5, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.Ls2_vec
.Ls2_tail:
	cmpq	%rdi, %rax
	jge	.Ls2_next
	vmovsd	(%r11,%rax,8), %xmm5
	vmovsd	(%r13,%rax,8), %xmm6
	vmulsd	%xmm6, %xmm4, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmovsd	%xmm5, (%r11,%rax,8)
	incq	%rax
	jmp	.Ls2_tail
.Ls2_next:
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	jmp	.Ls2_row
.Ls2_done:

/* ---------------- Step 3: x = x + z ---------------- */
	xorq	%rax, %rax
.Ls3_vec:
	cmpq	%r15, %rax
	jge	.Ls3_tail
	vmovupd	(%r11,%rax,8), %ymm4
	vmovupd	(%r12,%rax,8), %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovupd	%ymm4, (%r11,%rax,8)
	addq	$4, %rax
	jmp	.Ls3_vec
.Ls3_tail:
	cmpq	%rdi, %rax
	jge	.Ls3_done
	vmovsd	(%r11,%rax,8), %xmm4
	vmovsd	(%r12,%rax,8), %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rax,8)
	incq	%rax
	jmp	.Ls3_tail
.Ls3_done:

/* ---------------- Step 4: w = w + alpha * A x ---------------- */
	movq	%rsi, %r13		/* reset row pointer */
	xorq	%r14, %r14		/* i = 0 */
.Ls4_row:
	cmpq	%rdi, %r14
	jge	.Ls4_done
	vxorpd	%ymm4, %ymm4, %ymm4	/* dot accumulator */
	xorq	%rax, %rax		/* j = 0 */
.Ls4_vec:
	cmpq	%r15, %rax
	jge	.Ls4_red
	vmovupd	(%r13,%rax,8), %ymm5	/* A[i][j..j+3] */
	vmovupd	(%r11,%rax,8), %ymm6	/* x[j..j+3] */
	vmulpd	%ymm6, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	addq	$4, %rax
	jmp	.Ls4_vec
.Ls4_red:
	vextractf128 $1, %ymm4, %xmm5
	vaddpd	%xmm5, %xmm4, %xmm4	/* fold high 128 into low */
	vunpckhpd %xmm4, %xmm4, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4	/* scalar dot product in low lane */
.Ls4_tail:
	cmpq	%rdi, %rax
	jge	.Ls4_store
	vmovsd	(%r13,%rax,8), %xmm5
	vmovsd	(%r11,%rax,8), %xmm6
	vmulsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	incq	%rax
	jmp	.Ls4_tail
.Ls4_store:
	vmulsd	%xmm0, %xmm4, %xmm4	/* alpha * dot */
	vmovsd	(%r10,%r14,8), %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4	/* w[i] + alpha*dot */
	vmovsd	%xmm4, (%r10,%r14,8)
	leaq	(%r13,%rdi,8), %r13
	incq	%r14
	jmp	.Ls4_row
.Ls4_done:

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
