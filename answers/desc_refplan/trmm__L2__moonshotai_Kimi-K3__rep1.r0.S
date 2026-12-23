	.text
	.globl	trmm
	.type	trmm, @function
/* void trmm(long m, long n, double alpha, const double *A, double *B)
   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
   Computes B = alpha * A^T * B in place, A unit lower triangular.
   Row i of the result: alpha * (B[i] + sum_{k=i+1}^{m-1} A[k][i] * B[k]).
   Rows are processed in increasing i, so all rows read (k > i) are still
   unmodified. */
trmm:
	pushq	%rbx
	pushq	%r12

	vbroadcastsd	%xmm0, %ymm0		/* ymm0 = alpha in all 4 lanes; low lane of xmm0 keeps alpha */

	movq	%rsi, %r12
	andq	$-4, %r12			/* r12 = n & -4: vector limit, multiples of 4 */

	xorq	%r9, %r9			/* i = 0 */
	movq	%rcx, %r8			/* r8 = &B[i][0] */

.Li_loop:
	cmpq	%rdi, %r9
	jge	.Li_done

	/* k = i+1; r10 = &B[k][0]; rax = &A[k][i] */
	leaq	1(%r9), %r11			/* k = i + 1 */
	movq	%rsi, %rax
	imulq	%r11, %rax			/* n*k */
	leaq	(%rcx,%rax,8), %r10		/* &B[k][0] = B + 8*n*k */
	movq	%rdi, %rax
	imulq	%r11, %rax			/* m*k */
	addq	%r9, %rax			/* m*k + i */
	leaq	(%rdx,%rax,8), %rax		/* &A[k][i] = A + 8*(m*k + i) */

.Lk_loop:
	cmpq	%rdi, %r11
	jge	.Lk_done

	vbroadcastsd	(%rax), %ymm2		/* ymm2 = A[k][i]; low lane of xmm2 = A[k][i] */

	/* vector part: j = 0 .. r12-1, four doubles at a time */
	xorq	%rbx, %rbx			/* j = 0 */
.Lkv_loop:
	cmpq	%r12, %rbx
	jge	.Lkv_done
	vmovupd	(%r10,%rbx,8), %ymm4		/* B[k][j..j+3] */
	vmulpd	%ymm2, %ymm4, %ymm3		/* A[k][i] * B[k][j..j+3] */
	vaddpd	(%r8,%rbx,8), %ymm3, %ymm3	/* += B[i][j..j+3] (unaligned mem operand is legal for VEX) */
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Lkv_loop
.Lkv_done:

	/* scalar tail: j = r12 .. n-1 */
.Lks_loop:
	cmpq	%rsi, %rbx
	jge	.Lks_done
	vmovsd	(%r10,%rbx,8), %xmm4
	vmulsd	%xmm2, %xmm4, %xmm3
	vaddsd	(%r8,%rbx,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	incq	%rbx
	jmp	.Lks_loop
.Lks_done:

	leaq	(%rax,%rdi,8), %rax		/* &A[k+1][i]   (advance by 8*m) */
	leaq	(%r10,%rsi,8), %r10		/* &B[k+1][0]   (advance by 8*n) */
	incq	%r11
	jmp	.Lk_loop
.Lk_done:

	/* scale row i by alpha: vector part */
	xorq	%rbx, %rbx			/* j = 0 */
.Lsv_loop:
	cmpq	%r12, %rbx
	jge	.Lsv_done
	vmovupd	(%r8,%rbx,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%rbx,8)
	addq	$4, %rbx
	jmp	.Lsv_loop
.Lsv_done:

	/* scale row i by alpha: scalar tail */
.Lss_loop:
	cmpq	%rsi, %rbx
	jge	.Lss_done
	vmovsd	(%r8,%rbx,8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%rbx,8)
	incq	%rbx
	jmp	.Lss_loop
.Lss_done:

	leaq	(%r8,%rsi,8), %r8		/* &B[i+1][0] */
	incq	%r9
	jmp	.Li_loop
.Li_done:

	popq	%r12
	popq	%rbx
	vzeroupper
	ret
	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
