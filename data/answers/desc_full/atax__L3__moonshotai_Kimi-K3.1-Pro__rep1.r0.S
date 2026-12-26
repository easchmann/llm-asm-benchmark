	.text
	.globl	atax
	.type	atax, @function

# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# Arguments:
#   rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp
#
# Callee-saved registers used:
#   r12 = current A row
#   r13 = original A pointer
#   r14 = size of an A row in bytes

atax:
	pushq	%r12
	pushq	%r13
	pushq	%r14

	movq	%rdx, %r13
	movq	%rdx, %r12
	movq	%rsi, %r14
	shlq	$3, %r14

	# tmp[i] = sum_j A[i*n+j] * x[j]
	xorq	%r10, %r10                # i = 0

.Ltmp_row_loop:
	vxorpd	%ymm0, %ymm0, %ymm0       # four vector accumulators
	xorq	%r11, %r11                # j = 0
	movq	%rsi, %rax
	andq	$-4, %rax                 # vectorized portion of n

.Ltmp_vector_test:
	cmpq	%rax, %r11
	jae	.Ltmp_reduce
	vmovupd	(%r12,%r11,8), %ymm1
	vmovupd	(%rcx,%r11,8), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %r11
	jmp	.Ltmp_vector_test

.Ltmp_reduce:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

.Ltmp_scalar_test:
	cmpq	%rsi, %r11
	jae	.Ltmp_store
	vmovsd	(%r12,%r11,8), %xmm1
	vmulsd	(%rcx,%r11,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%r11
	jmp	.Ltmp_scalar_test

.Ltmp_store:
	vmovsd	%xmm0, (%r9,%r10,8)
	addq	%r14, %r12                # advance to the next A row
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Ltmp_row_loop

	# Set every y[j] to zero before accumulating A^T * tmp.
	vxorpd	%ymm0, %ymm0, %ymm0
	xorq	%r11, %r11
	movq	%rsi, %rax
	andq	$-4, %rax

.Lzero_vector_test:
	cmpq	%rax, %r11
	jae	.Lzero_scalar_test
	vmovupd	%ymm0, (%r8,%r11,8)
	addq	$4, %r11
	jmp	.Lzero_vector_test

.Lzero_scalar_test:
	cmpq	%rsi, %r11
	jae	.Lzero_done
	vmovsd	%xmm0, (%r8,%r11,8)
	incq	%r11
	jmp	.Lzero_scalar_test

.Lzero_done:
	# For each row i, add tmp[i] * A[i,j] to y[j].
	movq	%r13, %r12
	xorq	%r10, %r10                # i = 0

.Ly_row_loop:
	vbroadcastsd (%r9,%r10,8), %ymm2  # all lanes contain tmp[i]
	xorq	%r11, %r11                # j = 0
	movq	%rsi, %rax
	andq	$-4, %rax

.Ly_vector_test:
	cmpq	%rax, %r11
	jae	.Ly_scalar_test
	vmovupd	(%r12,%r11,8), %ymm1
	vmulpd	%ymm2, %ymm1, %ymm1
	vaddpd	(%r8,%r11,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%r8,%r11,8)
	addq	$4, %r11
	jmp	.Ly_vector_test

.Ly_scalar_test:
	cmpq	%rsi, %r11
	jae	.Ly_row_done
	vmovsd	(%r12,%r11,8), %xmm1
	vmulsd	%xmm2, %xmm1, %xmm1
	vaddsd	(%r8,%r11,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%r11,8)
	incq	%r11
	jmp	.Ly_scalar_test

.Ly_row_done:
	addq	%r14, %r12
	incq	%r10
	cmpq	%rdi, %r10
	jb	.Ly_row_loop

	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.size	atax, .-atax
	.section	.note.GNU-stack,"",@progbits
