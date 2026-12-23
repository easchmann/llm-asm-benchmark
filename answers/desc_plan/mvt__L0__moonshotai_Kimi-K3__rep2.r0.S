	.text
	.globl	mvt
	.type	mvt, @function

/* void mvt(long n, double *x1, double *x2,
 *          const double *y_1, const double *y_2, const double *A)
 *
 * rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
 *
 * r10 = 8*n        (row stride of A, byte length of each vector)
 * r11 = 8*n - 32   (max start offset of a full 4-double vector; signed,
 *                   negative for n < 4, so vector loops fall through)
 * rbx = inner byte offset, r12 = outer index, rax = current row of A
 */
mvt:
	pushq	%rbx
	pushq	%r12

	leaq	(,%rdi,8), %r10
	leaq	-32(%r10), %r11

	/* ---------------- Part 1: x1[i] += A[i][:] . y_1 ---------------- */
	movq	%r9, %rax			/* rax = &A[0][0] */
	xorl	%r12d, %r12d			/* i = 0 */
	jmp	.Lp1_cond
.Lp1_outer:
	vxorpd	%ymm0, %ymm0, %ymm0		/* dot-product accumulator */
	xorl	%ebx, %ebx			/* j*8 = 0 */
.Lp1_vec:
	cmpq	%r11, %rbx			/* while (rbx <= 8n-32), signed */
	jg	.Lp1_reduce
	vmovupd	(%rax,%rbx), %ymm1		/* A[i][j..j+3] */
	vmovupd	(%rcx,%rbx), %ymm2		/* y_1[j..j+3] */
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rbx
	jmp	.Lp1_vec
.Lp1_reduce:					/* horizontal sum of ymm0 -> xmm0 */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Lp1_tail:
	cmpq	%r10, %rbx			/* while (rbx < 8n) */
	jge	.Lp1_commit
	vmovsd	(%rax,%rbx), %xmm1		/* A[i][j] */
	vmulsd	(%rcx,%rbx), %xmm1, %xmm1	/* ... * y_1[j] */
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rbx
	jmp	.Lp1_tail
.Lp1_commit:
	vaddsd	(%rsi), %xmm0, %xmm0		/* add initial x1[i] */
	vmovsd	%xmm0, (%rsi)
	addq	$8, %rsi			/* rsi = &x1[i+1] */
	addq	%r10, %rax			/* next row of A */
	incq	%r12
.Lp1_cond:
	cmpq	%rdi, %r12
	jl	.Lp1_outer

	/* ------------- Part 2: x2[:] += A[j][:] * y_2[j] ------------- */
	movq	%r9, %rax			/* rax = &A[0][0] */
	xorl	%r12d, %r12d			/* j = 0 */
	jmp	.Lp2_cond
.Lp2_outer:
	vbroadcastsd	(%r8,%r12,8), %ymm3	/* ymm3 = y_2[j] (all lanes) */
	xorl	%ebx, %ebx			/* i*8 = 0 */
.Lp2_vec:
	cmpq	%r11, %rbx			/* while (rbx <= 8n-32), signed */
	jg	.Lp2_tail
	vmovupd	(%rax,%rbx), %ymm0		/* A[j][i..i+3] */
	vmulpd	%ymm3, %ymm0, %ymm0
	vaddpd	(%rdx,%rbx), %ymm0, %ymm0	/* + x2[i..i+3] */
	vmovupd	%ymm0, (%rdx,%rbx)
	addq	$32, %rbx
	jmp	.Lp2_vec
.Lp2_tail:
	cmpq	%r10, %rbx			/* while (rbx < 8n) */
	jge	.Lp2_next
	vmovsd	(%rax,%rbx), %xmm0		/* A[j][i] */
	vmulsd	%xmm3, %xmm0, %xmm0		/* ... * y_2[j] (low lane) */
	vaddsd	(%rdx,%rbx), %xmm0, %xmm0	/* + x2[i] */
	vmovsd	%xmm0, (%rdx,%rbx)
	addq	$8, %rbx
	jmp	.Lp2_tail
.Lp2_next:
	addq	%r10, %rax			/* next row of A */
	incq	%r12
.Lp2_cond:
	cmpq	%rdi, %r12
	jl	.Lp2_outer

	vzeroupper
	popq	%r12
	popq	%rbx
	ret
	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
