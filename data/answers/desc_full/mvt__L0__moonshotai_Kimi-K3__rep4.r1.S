/* mvt.S --- x86-64 (System V AMD64) implementation of:
 *
 *   void mvt(long n, double *x1, double *x2,
 *            const double *y_1, const double *y_2, const double *A)
 *
 * Computes  x1 += A * y_1   and   x2 += A^T * y_2.
 *
 * Register map (arguments):
 *   %rdi = n, %rsi = x1, %rdx = x2, %rcx = y_1, %r8 = y_2, %r9 = A
 *
 * Strategy: one pass over the rows of A.  For row i:
 *   1) x1[i] += dot(A[i][0..n-1], y_1[0..n-1])    (4-wide AVX + hsum)
 *   2) x2[j] += A[i][j] * y_2[i]  for all j       (row AXPY, y_2[i] broadcast)
 * The 4-wide vector loops are guarded so they only run when n >= 4;
 * the scalar tails handle the remaining n % 4 elements (and all of n < 4).
 */
	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	pushq	%rbx
	movq	%rdi, %rbx
	andq	$-4, %rbx		# rbx = n rounded down to multiple of 4
	xorl	%r10d, %r10d		# i = 0
	movq	%r9, %r11		# r11 = pointer to row A[i]

.Louter_i:
	/* ---- x1[i] += sum_j A[i*n+j] * y_1[j] ---- */
	vxorpd	%ymm0, %ymm0, %ymm0	# vector accumulator (also zeroes xmm0)
	xorl	%eax, %eax		# j = 0
	testq	%rbx, %rbx
	jz	.Ldot_scalar		# n < 4: skip vector loop entirely
.Ldot_vec:
	vmovupd	(%r11,%rax,8), %ymm1
	vmulpd	(%rcx,%rax,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rax
	cmpq	%rbx, %rax
	jb	.Ldot_vec
	/* horizontal sum of ymm0 into xmm0 */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
.Ldot_scalar:				# tail: remaining n % 4 elements
	cmpq	%rdi, %rax
	jae	.Ldot_done
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	(%rcx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	jmp	.Ldot_scalar
.Ldot_done:
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%r10,8)

	/* ---- x2[j] += A[i*n+j] * y_2[i]  for all j ---- */
	vbroadcastsd (%r8,%r10,8), %ymm0	# ymm0 = y_2[i] in all 4 lanes
	xorl	%eax, %eax		# j = 0
	testq	%rbx, %rbx
	jz	.Laxpy_scalar		# n < 4: skip vector loop entirely
.Laxpy_vec:
	vmovupd	(%rdx,%rax,8), %ymm1
	vmulpd	(%r11,%rax,8), %ymm0, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%rax,8)
	addq	$4, %rax
	cmpq	%rbx, %rax
	jb	.Laxpy_vec
.Laxpy_scalar:				# tail: remaining n % 4 elements
	cmpq	%rdi, %rax
	jae	.Laxpy_done
	vmovsd	(%rdx,%rax,8), %xmm1
	vmulsd	(%r11,%rax,8), %xmm0, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rax,8)
	incq	%rax
	jmp	.Laxpy_scalar
.Laxpy_done:

	incq	%r10			# i++
	leaq	(%r11,%rdi,8), %r11	# advance row pointer by n doubles
	cmpq	%rdi, %r10
	jb	.Louter_i

	vzeroupper
	popq	%rbx
	ret
	.size	mvt, .-mvt
	.section .note.GNU-stack,"",@progbits
