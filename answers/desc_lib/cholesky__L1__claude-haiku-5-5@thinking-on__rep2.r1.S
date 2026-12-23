	.text
	.globl	cholesky
	.type	cholesky, @function

/* long cholesky(long n, double *A)
   rdi = n (kept in r12), rsi = A (kept in r13)

   Register use:
     rbx = j          r15 = i
     r14 = k          rbp = base of row j (A + j*n)
     rdx = base of row i
     xmm0 = sqrt(d) = A[j][j] after the diagonal step
     xmm1 = running sum, xmm2 = scratch
*/

cholesky:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* A */
	xorl	%ebx, %ebx		/* j = 0 */

.Louter_j:
	cmpq	%r12, %rbx		/* j >= n ? */
	jge	.Ldone_ok

	/* rbp = A + j*n*8 */
	movq	%rbx, %rbp
	imulq	%r12, %rbp
	leaq	(%r13,%rbp,8), %rbp

	/* sum = sum_{k<j} A[j][k]^2 */
	pxorpd	%xmm1, %xmm1
	xorl	%r14d, %r14d		/* k = 0 */
.Lsum_jj:
	cmpq	%rbx, %r14		/* k >= j ? */
	jge	.Lsum_jj_done
	movsd	(%rbp,%r14,8), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	incq	%r14
	jmp	.Lsum_jj
.Lsum_jj_done:

	/* d = A[j][j] - sum */
	movsd	(%rbp,%rbx,8), %xmm0
	subsd	%xmm1, %xmm0

	/* if not (d > 0) return j+1 ; NaN sets CF so ja is not taken */
	pxorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm0
	ja	.Lpos
	leaq	1(%rbx), %rax
	jmp	.Lepilogue

.Lpos:
	sqrtsd	%xmm0, %xmm0		/* s = sqrt(d) */
	movsd	%xmm0, (%rbp,%rbx,8)	/* A[j][j] = s */

	/* for i = j+1 .. n-1 */
	leaq	1(%rbx), %r15
.Li_loop:
	cmpq	%r12, %r15		/* i >= n ? */
	jge	.Li_done

	/* rdx = A + i*n*8 */
	movq	%r15, %rdx
	imulq	%r12, %rdx
	leaq	(%r13,%rdx,8), %rdx

	/* sum = sum_{k<j} A[i][k]*A[j][k] */
	pxorpd	%xmm1, %xmm1
	xorl	%r14d, %r14d
.Lsum_ij:
	cmpq	%rbx, %r14
	jge	.Lsum_ij_done
	movsd	(%rdx,%r14,8), %xmm2
	mulsd	(%rbp,%r14,8), %xmm2
	addsd	%xmm2, %xmm1
	incq	%r14
	jmp	.Lsum_ij
.Lsum_ij_done:

	/* A[i][j] = (A[i][j] - sum) / s */
	movsd	(%rdx,%rbx,8), %xmm2
	subsd	%xmm1, %xmm2
	divsd	%xmm0, %xmm2
	movsd	%xmm2, (%rdx,%rbx,8)

	incq	%r15
	jmp	.Li_loop
.Li_done:

	incq	%rbx
	jmp	.Louter_j

.Ldone_ok:
	xorl	%eax, %eax

.Lepilogue:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	cholesky, .-cholesky

	.section	.note.GNU-stack,"",@progbits
