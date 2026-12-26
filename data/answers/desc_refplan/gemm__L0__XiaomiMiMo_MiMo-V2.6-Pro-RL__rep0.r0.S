	.text
	.globl	gemm
	.type	gemm, @function
# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
# SysV: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta,
#       rcx=C, r8=A, r9=B
#
# Registers:
#   rdi  - remaining rows of C
#   rcx  - current row of C
#   r8   - current row of A
#   r9   - B (base, never changed)
#   r10  - current row of B
#   r11  - k
#   rax  - column index j
#   rbx  - nj & ~3  (end of the vector part over columns; callee-saved)
#   ymm5 - beta broadcast (4 lanes)
#   ymm2 - alpha * A[i][k] broadcast (4 lanes)
#   xmm0 (alpha), xmm1 (beta) kept untouched for the scalar parts
gemm:
	pushq	%rbx

	movq	%rsi, %rbx
	andq	$-4, %rbx			# rbx = nj & ~3

	vbroadcastsd	%xmm1, %ymm5		# ymm5 = [beta]*4

	testq	%rdi, %rdi
	jle	.Ldone

.Lrow:
	# ---------------- C[i][*] *= beta ----------------
	xorq	%rax, %rax
.Lscale_vec:
	cmpq	%rbx, %rax
	jge	.Lscale_scalar
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm3, %ymm5, %ymm3		# ymm3 = C * beta
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vec

.Lscale_scalar:
	cmpq	%rsi, %rax
	jge	.Lscale_end
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm3, %xmm1, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lscale_scalar
.Lscale_end:

	# ------- C[i][*] += alpha * A[i][k] * B[k][*] -------
	testq	%rdx, %rdx
	jle	.Lnext_row

	movq	%r9, %r10			# r10 = row k of B
	xorq	%r11, %r11			# k = 0

.Lkloop:
	vmulsd	(%r8,%r11,8), %xmm0, %xmm2	# xmm2 = alpha * A[i][k]
	vbroadcastsd	%xmm2, %ymm2

	xorq	%rax, %rax
.Laxpy_vec:
	cmpq	%rbx, %rax
	jge	.Laxpy_scalar
	vmovupd	(%r10,%rax,8), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm3		# product = s * B
	vmovupd	(%rcx,%rax,8), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4		# C = C + product
	vmovupd	%ymm4, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Laxpy_vec

.Laxpy_scalar:
	cmpq	%rsi, %rax
	jge	.Laxpy_end
	vmovsd	(%r10,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vmovsd	(%rcx,%rax,8), %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%rcx,%rax,8)
	incq	%rax
	jmp	.Laxpy_scalar
.Laxpy_end:

	leaq	(%r10,%rsi,8), %r10		# next row of B
	incq	%r11
	cmpq	%rdx, %r11
	jl	.Lkloop

.Lnext_row:
	leaq	(%rcx,%rsi,8), %rcx		# next row of C
	leaq	(%r8,%rdx,8), %r8		# next row of A
	decq	%rdi
	jg	.Lrow

.Ldone:
	vzeroupper
	popq	%rbx
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
