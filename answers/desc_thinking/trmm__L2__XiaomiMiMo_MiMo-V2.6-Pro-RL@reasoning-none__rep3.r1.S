	.text
	.globl	trmm
	.type	trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#
# SysV AMD64:
#   rdi  = m
#   rsi  = n
#   xmm0 = alpha
#   rdx  = A  (m x m, row-major, unit lower triangular; only strictly lower used)
#   rcx  = B  (m x n, row-major; in/out)
#
# Computes B := alpha * A^T * B.
#
# Output row i is
#   alpha * ( B[i,:] + sum_{k=i+1}^{m-1} A[k][i] * B[k,:] )
#
# We iterate k = 0..m-1.  Rows >= k are still the original B at step k.
# Step k: (1) scale row k by alpha in place, then (2) for i = 0..k-1
#   update row i with  B[i,:] += A[k][i] * (alpha-scaled row k).
# At the end row i holds
#   alpha*B_orig[i,:] + sum_{k>i} A[k][i] * (alpha*B_orig[k,:])
#     = alpha * sum_{k>=i} A[k][i] * B_orig[k,:]
#     = alpha * A^T[i,:] * B_orig
# as required.  Rows i are written concurrently with reads of higher rows
# j > i, so no extra storage is needed.

trmm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12              # r12 = m
	movq	%rsi, %r13              # r13 = n
	movq	%rdx, %r14              # r14 = A
	movq	%rcx, %r15              # r15 = B

	# Row strides in bytes
	movq	%r12, %rbp
	shlq	$3, %rbp                # rbp = m*8 (stride between rows of A)
	movq	%r13, %rbx
	shlq	$3, %rbx                # rbx = n*8 (stride between rows of B)

	# Broadcast alpha to ymm15 (xmm15.lane0 also = alpha)
	vbroadcastsd %xmm0, %ymm15

	# n_full = n & ~3 ; n_tail = n & 3
	movq	%r13, %r8
	andq	$-4, %r8
	movq	%r13, %r9
	andq	$3, %r9

	xorq	%r11, %r11              # r11 = k = 0

.Lk_loop:
	cmpq	%r12, %r11
	jge	.Lk_exit

	# rdi = &B[k][0]
	imulq	%rbx, %r11, %rax
	leaq	(%r15, %rax), %rdi

	# rsi = &A[k][0]
	imulq	%rbp, %r11, %rax
	leaq	(%r14, %rax), %rsi

	# -------- scale row k by alpha --------
	testq	%r8, %r8
	jz	.Lscale_tail

	movq	%rdi, %rax
	movq	%r8, %rdx
	shrq	$2, %rdx                # rdx = n_full/4 iterations
.Lscale_vec_loop:
	vmovupd	(%rax), %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rax)
	addq	$32, %rax
	decq	%rdx
	jnz	.Lscale_vec_loop

.Lscale_tail:
	testq	%r9, %r9
	jz	.Lscale_end
	leaq	(%rdi, %r8, 8), %rax
	movq	%r9, %rdx
.Lscale_tail_loop:
	vmovsd	(%rax), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	decq	%rdx
	jnz	.Lscale_tail_loop
.Lscale_end:

	# -------- update rows i = 0 .. k-1 --------
	xorq	%r10, %r10              # r10 = i = 0
.Li_loop:
	cmpq	%r11, %r10
	jge	.Li_exit

	# aik = A[k][i]
	vmovsd	(%rsi, %r10, 8), %xmm0
	vbroadcastsd %xmm0, %ymm14

	# rax = &B[i][0]
	imulq	%rbx, %r10, %rax
	addq	%r15, %rax

	# Vector update over n_full columns
	testq	%r8, %r8
	jz	.Lupd_tail
	movq	%rdi, %rcx              # cursor over row k (read)
	movq	%rax, %rdx              # cursor over row i (read+write)
	movq	%r8, %rax
	shrq	$2, %rax
.Lupd_vec_loop:
	vmovupd	(%rcx), %ymm0
	vmulpd	%ymm14, %ymm0, %ymm0
	vaddpd	(%rdx), %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx)
	addq	$32, %rcx
	addq	$32, %rdx
	decq	%rax
	jnz	.Lupd_vec_loop

.Lupd_tail:
	testq	%r9, %r9
	jz	.Li_body_end

	imulq	%rbx, %r10, %rax
	addq	%r15, %rax
	leaq	(%rax, %r8, 8), %rax    # &B[i][n_full]
	leaq	(%rdi, %r8, 8), %rcx    # &B[k][n_full]
	movq	%r9, %rdx
.Lupd_tail_loop:
	vmovsd	(%rcx), %xmm0
	vmulsd	%xmm14, %xmm0, %xmm0
	vaddsd	(%rax), %xmm0, %xmm0
	vmovsd	%xmm0, (%rax)
	addq	$8, %rax
	addq	$8, %rcx
	decq	%rdx
	jnz	.Lupd_tail_loop

.Li_body_end:
	incq	%r10
	jmp	.Li_loop

.Li_exit:
	incq	%r11
	jmp	.Lk_loop

.Lk_exit:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
