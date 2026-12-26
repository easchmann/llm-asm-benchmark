	.text
	.globl	gemm
	.type	gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# SysV AMD64 argument mapping:
#   rdi = ni, rsi = nj, rdx = nk
#   xmm0 = alpha, xmm1 = beta
#   rcx = C, r8 = A, r9 = B
#
# Row-major indexing: x[i][j] at base + 8*(i*cols + j).
# Strategy: vectorize across j (columns).
#   ymm13 = alpha broadcast, ymm14 = beta broadcast (built once).
#   Main path: 4 columns per chunk, acc in ymm12, inner loop over k
#   broadcasting A[i][k] and loading B[k][j..j+3].
#   Tails: 2-wide xmm chunk if (nj & 2), scalar chunk if (nj & 1).
# Register roles after prologue:
#   rdi = rows remaining, rsi = nj, rbx = 8*nj (B/C row stride),
#   rbp = 8*nk (A row stride), rcx = C base, r8 = A base, r9 = B base,
#   r12 = &A[i][0], r13 = &C[i][0], r14 = &B[0][j] (chunk),
#   r15 = &C[i][j] (chunk), r11 = B + 8*(nj & ~3) (quad bound),
#   rax = A-row walk pointer, r10 = B walk pointer, rdx = A-row end.

gemm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Precompute byte strides and loop bounds.
	leaq	0(,%rsi,8), %rbx	# rbx = 8*nj (row stride of B and C)
	leaq	0(,%rdx,8), %rbp	# rbp = 8*nk (row stride of A)
	movq	%rsi, %rax
	andq	$-4, %rax		# rax = nj & ~3
	leaq	(%r9,%rax,8), %r11	# r11 = B + 8*(nj & ~3): quad-loop bound

	# Broadcast alpha into all lanes of ymm13.
	vunpcklpd	%xmm0, %xmm0, %xmm13
	vinsertf128	$1, %xmm13, %ymm13, %ymm13
	# Broadcast beta into all lanes of ymm14.
	vunpcklpd	%xmm1, %xmm1, %xmm14
	vinsertf128	$1, %xmm14, %ymm14, %ymm14

	movq	%r8, %r12		# r12 = &A[i][0]
	movq	%rcx, %r13		# r13 = &C[i][0]

.Lrow_loop:
	movq	%r9, %r14		# r14 = &B[0][j] for current chunk
	movq	%r13, %r15		# r15 = &C[i][j] for current chunk

	# ---- 4-wide main loop over j ----
.Lquad_loop:
	cmpq	%r11, %r14
	jae	.Lpair_tail
	vxorpd	%ymm12, %ymm12, %ymm12	# acc = 0
	movq	%r12, %rax		# rax walks A[i][k]
	movq	%r14, %r10		# r10 walks B[k][j..j+3]
	leaq	(%r12,%rbp), %rdx	# rdx = end of A row
.Lquad_k:
	vbroadcastsd	(%rax), %ymm15	# A[i][k] in all lanes
	addq	$8, %rax
	vmovupd	(%r10), %ymm11		# B[k][j..j+3]
	vmulpd	%ymm11, %ymm15, %ymm11
	vaddpd	%ymm11, %ymm12, %ymm12
	addq	%rbx, %r10		# next B row
	cmpq	%rdx, %rax
	jb	.Lquad_k
	# C = alpha*acc + beta*C
	vmulpd	%ymm13, %ymm12, %ymm12
	vmovupd	(%r15), %ymm11
	vmulpd	%ymm14, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm12, %ymm12
	vmovupd	%ymm12, (%r15)
	addq	$32, %r14
	addq	$32, %r15
	jmp	.Lquad_loop

	# ---- 2-wide tail if (nj & 2) ----
.Lpair_tail:
	testq	$2, %rsi
	je	.Lscalar_tail
	vxorpd	%xmm12, %xmm12, %xmm12
	movq	%r12, %rax
	movq	%r14, %r10
	leaq	(%r12,%rbp), %rdx
.Lpair_k:
	vmovsd	(%rax), %xmm15		# A[i][k]
	vunpcklpd	%xmm15, %xmm15, %xmm15	# duplicate into both lanes
	addq	$8, %rax
	vmovupd	(%r10), %xmm11		# B[k][j..j+1]
	vmulpd	%xmm11, %xmm15, %xmm11
	vaddpd	%xmm11, %xmm12, %xmm12
	addq	%rbx, %r10
	cmpq	%rdx, %rax
	jb	.Lpair_k
	vmulpd	%xmm13, %xmm12, %xmm12
	vmovupd	(%r15), %xmm11
	vmulpd	%xmm14, %xmm11, %xmm11
	vaddpd	%xmm11, %xmm12, %xmm12
	vmovupd	%xmm12, (%r15)
	addq	$16, %r14
	addq	$16, %r15

	# ---- scalar tail if (nj & 1) ----
.Lscalar_tail:
	testq	$1, %rsi
	je	.Lrow_done
	vxorpd	%xmm12, %xmm12, %xmm12
	movq	%r12, %rax
	movq	%r14, %r10
	leaq	(%r12,%rbp), %rdx
.Lscalar_k:
	vmovsd	(%rax), %xmm15		# A[i][k]
	addq	$8, %rax
	vmovsd	(%r10), %xmm11		# B[k][j]
	vmulsd	%xmm11, %xmm15, %xmm11
	vaddsd	%xmm11, %xmm12, %xmm12
	addq	%rbx, %r10
	cmpq	%rdx, %rax
	jb	.Lscalar_k
	vmulsd	%xmm13, %xmm12, %xmm12	# alpha*acc (low lane holds alpha)
	vmovsd	(%r15), %xmm11
	vmulsd	%xmm14, %xmm11, %xmm11	# beta*C (low lane holds beta)
	vaddsd	%xmm11, %xmm12, %xmm12
	vmovsd	%xmm12, (%r15)

.Lrow_done:
	addq	%rbp, %r12		# advance A row base
	addq	%rbx, %r13		# advance C row base
	decq	%rdi
	jne	.Lrow_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
