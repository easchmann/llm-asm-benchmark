/* void syrk(long n, long m, double alpha, double beta,
 *           double *C, const double *A)
 *
 * System V ABI:
 *   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
 *
 * Register use:
 *   rbx = m & -4        (end index of the 4-wide vector part of k)
 *   r9  = &C[i][0]      (advances by 8*n per row)
 *   rdx = i             (row index; C pointer was moved to r9)
 *   r8  = &A[i][0]      (advances by 8*m per row)
 *   r10 = &A[j][0]      (reset to A each row, advances by 8*m per j)
 *   r11 = j, rax = k
 *   ymm2 = dot-product accumulator, ymm3/xmm4 = temporaries
 *   xmm0 = alpha, xmm1 = beta (never clobbered)
 */

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	pushq	%rbx
	movq	%rsi, %rbx
	andq	$-4, %rbx		/* rbx = m & -4 */
	movq	%rdx, %r9		/* r9 = &C[0][0] */
	xorl	%edx, %edx		/* i = 0 */
	movq	%rcx, %r8		/* r8 = &A[0][0] */

.Lrow:
	cmpq	%rdi, %rdx		/* while (i < n) */
	jge	.Ldone

	movq	%rcx, %r10		/* r10 = &A[0][0] */
	xorl	%r11d, %r11d		/* j = 0 */

.Lcol:
	/* d = sum over k of A[i][k] * A[j][k] */
	xorl	%eax, %eax		/* k = 0 */
	vxorpd	%ymm2, %ymm2, %ymm2

.Lvec:					/* 4-wide part: k < m & -4 */
	cmpq	%rbx, %rax
	jge	.Lvec_done
	vmovupd	(%r8,%rax,8), %ymm3
	vmulpd	(%r10,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	addq	$4, %rax
	jmp	.Lvec

.Lvec_done:
	/* horizontal sum of the 4 lanes of ymm2 into xmm2 */
	vextractf128	$1, %ymm2, %xmm3	/* xmm3 = lanes 2,3 */
	vaddpd	%xmm3, %xmm2, %xmm2		/* xmm2 = l0+l2, l1+l3 */
	vmovhlps	%xmm2, %xmm2, %xmm3	/* xmm3 low = xmm2 high */
	vaddsd	%xmm3, %xmm2, %xmm2		/* xmm2 low = d so far */

.Ltail:					/* scalar part: k < m */
	cmpq	%rsi, %rax
	jge	.Ltail_done
	vmovsd	(%r8,%rax,8), %xmm3
	vmulsd	(%r10,%rax,8), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	addq	$1, %rax
	jmp	.Ltail

.Ltail_done:
	/* C[i][j] = beta * C[i][j] + alpha * d */
	vmulsd	(%r9,%r11,8), %xmm1, %xmm3	/* beta * C[i][j] */
	vmulsd	%xmm2, %xmm0, %xmm4		/* alpha * d */
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9,%r11,8)

	addq	$1, %r11		/* j++ */
	lea	(%r10,%rsi,8), %r10	/* &A[j][0] += m */
	cmpq	%r11, %rdx		/* while (j <= i) */
	jge	.Lcol

	lea	(%r9,%rdi,8), %r9	/* &C[i][0] += n */
	lea	(%r8,%rsi,8), %r8	/* &A[i][0] += m */
	addq	$1, %rdx		/* i++ */
	jmp	.Lrow

.Ldone:
	vzeroupper
	popq	%rbx
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
