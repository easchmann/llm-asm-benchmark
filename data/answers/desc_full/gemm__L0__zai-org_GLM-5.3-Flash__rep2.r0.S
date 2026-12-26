# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# C[i*nj+j] *= beta; then for each k: C[i*nj+j] += alpha*A[i*nk+k]*B[k*nj+j]
#
# GNU assembler, AT&T syntax, System V AMD64.
# Uses AVX (256-bit) plus the AVX2 vbroadcastsd register form. No FMA, no AVX-512.

	.text
	.globl	gemm
	.type	gemm,@function
	.p2align 4
gemm:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	sub	$16, %rsp

	# Spill alpha/beta and broadcast both into ymm registers.
	vmovsd	%xmm0, (%rsp)			# save alpha
	vbroadcastsd	(%rsp), %ymm0		# ymm0 = alpha in all lanes
	vmovsd	%xmm1, 8(%rsp)			# save beta
	vbroadcastsd	8(%rsp), %ymm1		# ymm1 = beta in all lanes

	# Compute constant values from nj.
	mov	%rsi, %rbp
	shl	$3, %rbp			# rbp = nj*8 (row stride of C and B)

	mov	%rsi, %r13
	and	$-4, %r13
	shl	$3, %r13			# r13 = (nj & ~3)*8 : byte offset of scalar tail

	mov	%rsi, %r14
	and	$3, %r14			# r14 = number of scalar tail elements (nj % 4)

	# Setup base pointers / loop counters.
	mov	%rcx, %r10			# r10 = C row pointer
	mov	%r8, %r11			# r11 = A elements, advances 8 bytes per k
	mov	%rdi, %rsi			# rsi = i counter (ni)

.Li_loop:
	# ---- Pass 1: scale the C row by beta ------------------------------
	xor	%ebx, %ebx			# rbx = byte offset within the row
.Lbeta_vec:
	cmp	%r13, %rbx
	jae	.Lbeta_tail
	vmovupd	(%r10,%rbx), %ymm2
	vmulpd	%ymm2, %ymm1, %ymm2		# C * beta
	vmovupd	%ymm2, (%r10,%rbx)
	add	$32, %rbx
	jmp	.Lbeta_vec
.Lbeta_tail:
	test	%r14, %r14
	je	.Lbeta_done
	xor	%ecx, %ecx			# rcx = tail element counter
.Lbeta_tl:
	vmovsd	(%r10,%rbx), %xmm2
	vmulsd	%xmm2, %xmm1, %xmm2		# C * beta  (xmm1 low lane = beta)
	vmovsd	%xmm2, (%r10,%rbx)
	add	$8, %rbx
	inc	%rcx
	cmp	%r14, %rcx
	jb	.Lbeta_tl
.Lbeta_done:

	# ---- Pass 2: k loop, rank-1 update of the C row -------------------
	mov	%r9, %rax			# rax = B row pointer (starts at B)
	mov	%rdx, %r12			# r12 = k counter (nk)
.Lk_loop:
	# ymm2 = alpha * broadcast(A[i*nk + k]); low lane keeps scalar value
	vmovsd	(%r11), %xmm2
	vbroadcastsd	%xmm2, %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2

	xor	%ebx, %ebx			# rbx = byte offset within the row
.Lj_vec:
	cmp	%r13, %rbx
	jae	.Lj_tail
	vmovupd	(%rax,%rbx), %ymm3		# B[k*nj + j .. j+3]
	vmulpd	%ymm2, %ymm3, %ymm4		# alpha*a * B
	vaddpd	(%r10,%rbx), %ymm4, %ymm4	# += C
	vmovupd	%ymm4, (%r10,%rbx)
	add	$32, %rbx
	jmp	.Lj_vec
.Lj_tail:
	test	%r14, %r14
	je	.Lk_next
	xor	%ecx, %ecx
.Lj_tl:
	vmovsd	(%rax,%rbx), %xmm3		# B[k*nj + j]
	vmulsd	%xmm2, %xmm3, %xmm3		# alpha*a * B
	vaddsd	(%r10,%rbx), %xmm3, %xmm3	# += C
	vmovsd	%xmm3, (%r10,%rbx)
	add	$8, %rbx
	inc	%rcx
	cmp	%r14, %rcx
	jb	.Lj_tl
.Lk_next:
	add	$8, %r11			# advance A to element i*nk + k + 1
	add	%rbp, %rax			# advance B to row k+1
	dec	%r12
	jnz	.Lk_loop

	# Next row of C / next row of A.
	add	%rbp, %r10			# C row pointer += nj*8
	dec	%rsi				# i counter
	jnz	.Li_loop

	add	$16, %rsp
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
