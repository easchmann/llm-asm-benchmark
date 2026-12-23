/* long cholesky(long n, double *A)
   System V AMD64: n in %rdi, A in %rsi, return in %rax.
   Scalar SSE2, same operation order as the C reference. */

	.text
	.globl	cholesky
	.type	cholesky, @function

cholesky:
	push	%rbx
	push	%r12
	push	%r15

	mov	%rdi, %r9		/* r9  = n */
	mov	%rsi, %r15		/* r15 = A */
	xor	%r8, %r8		/* r8  = j */

.Lj_loop:
	cmp	%r9, %r8
	jge	.Ldone

	mov	%r8, %rbx
	imul	%r9, %rbx		/* rbx = j*n */

	/* d = A[j*n + j] */
	lea	(%rbx,%r8), %rax
	movsd	(%r15,%rax,8), %xmm0

	/* for k in [0, j): d -= A[j*n+k] * A[j*n+k] */
	xor	%r10, %r10		/* r10 = k */
.Lk1_loop:
	cmp	%r8, %r10
	jge	.Lk1_done
	lea	(%rbx,%r10), %rax
	movsd	(%r15,%rax,8), %xmm1
	mulsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	inc	%r10
	jmp	.Lk1_loop
.Lk1_done:

	/* if (!(d > 0.0)) return j + 1; also catches NaN */
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Lfail

	/* d = sqrt(d); A[j*n+j] = d */
	sqrtsd	%xmm0, %xmm0
	lea	(%rbx,%r8), %rax
	movsd	%xmm0, (%r15,%rax,8)

	/* for i in [j+1, n) */
	lea	1(%r8), %r11		/* r11 = i */
.Li_loop:
	cmp	%r9, %r11
	jge	.Lnext_j

	mov	%r11, %r12
	imul	%r9, %r12		/* r12 = i*n */

	/* s = A[i*n + j] */
	lea	(%r12,%r8), %rax
	movsd	(%r15,%rax,8), %xmm2

	/* for k in [0, j): s -= A[i*n+k] * A[j*n+k] */
	xor	%r10, %r10
.Lk2_loop:
	cmp	%r8, %r10
	jge	.Lk2_done
	lea	(%r12,%r10), %rax
	movsd	(%r15,%rax,8), %xmm3
	lea	(%rbx,%r10), %rax
	movsd	(%r15,%rax,8), %xmm4
	mulsd	%xmm4, %xmm3
	subsd	%xmm3, %xmm2
	inc	%r10
	jmp	.Lk2_loop
.Lk2_done:

	/* A[i*n + j] = s / d */
	divsd	%xmm0, %xmm2
	lea	(%r12,%r8), %rax
	movsd	%xmm2, (%r15,%rax,8)

	inc	%r11
	jmp	.Li_loop

.Lnext_j:
	inc	%r8
	jmp	.Lj_loop

.Ldone:
	xor	%eax, %eax
	jmp	.Lret

.Lfail:
	lea	1(%r8), %rax

.Lret:
	pop	%r15
	pop	%r12
	pop	%rbx
	ret

	.size	cholesky, .-cholesky

	.section	.note.GNU-stack,"",@progbits
