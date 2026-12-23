	.text
	.globl	gemm
	.type	gemm, @function

# void gemm(long ni, long nj, long nk, double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# Arguments (System V AMD64):
#   rdi = ni, rsi = nj, rdx = nk, rcx = C, r8 = A, r9 = B
#   xmm0 = alpha, xmm1 = beta
#
# Register plan after setup:
#   rdi = ni              rsi = nj (full column count)
#   rdx = nk              rcx = base of C (kept)
#   r8  = base of A       r9  = base of B
#   rbp = nj4 = nj & -4   rbx = row stride of B/C in bytes = nj*8
#   r12 = row stride of A in bytes = nk*8
#   r13 = &C[i][0]        r14 = &A[i][0]      r15 = &B[k][0]
#   r10 = i               r11 = k             rax = j
#   ymm0 = alpha x4       ymm1 = beta x4      ymm2 = s = alpha*A[i][k] x4
#   ymm3, ymm4 = temporaries

gemm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# ymm1 = broadcast of beta
	vmovddup	%xmm1, %xmm1		# xmm1 = [beta, beta]
	vinsertf128	$1, %xmm1, %ymm1, %ymm1	# ymm1 = [beta, beta, beta, beta]

	# ymm0 = broadcast of alpha
	vmovddup	%xmm0, %xmm0		# xmm0 = [alpha, alpha]
	vinsertf128	$1, %xmm0, %ymm0, %ymm0	# ymm0 = [alpha, alpha, alpha, alpha]

	leaq	(,%rsi,8), %rbx		# rbx = nj*8  (B/C row stride, bytes)
	leaq	(,%rdx,8), %r12		# r12 = nk*8  (A row stride, bytes)

	movq	%rsi, %rbp
	andq	$-4, %rbp		# rbp = nj4 = nj & -4 (vector trip count)

	movq	%rcx, %r13		# r13 = &C[0][0]
	movq	%r8,  %r14		# r14 = &A[0][0]
	xorq	%r10, %r10		# i = 0

.Li_loop:
	cmpq	%rdi, %r10
	jge	.Ldone

	# ---- Phase A: C[i][j] = beta * C[i][j], j = 0 .. nj-1 ----
	xorq	%rax, %rax		# j = 0
.Lscale_vec:
	cmpq	%rbp, %rax
	jge	.Lscale_scalar
	vmovupd	(%r13,%rax,8), %ymm3
	vmulpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm3, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lscale_vec
.Lscale_scalar:
	cmpq	%rsi, %rax
	jge	.Lscale_done
	vmovsd	(%r13,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.Lscale_scalar
.Lscale_done:

	# ---- Phase B: for k, C[i][:] += alpha * A[i][k] * B[k][:] ----
	movq	%r9, %r15		# r15 = &B[0][0]
	xorq	%r11, %r11		# k = 0
.Lk_loop:
	cmpq	%rdx, %r11
	jge	.Lk_done

	vbroadcastsd	(%r14,%r11,8), %ymm2	# ymm2 = A[i][k] x4
	vmulpd	%ymm0, %ymm2, %ymm2		# ymm2 = s = alpha*A[i][k] x4

	xorq	%rax, %rax		# j = 0
.Lacc_vec:
	cmpq	%rbp, %rax
	jge	.Lacc_scalar
	vmovupd	(%r15,%rax,8), %ymm3	# B[k][j..j+3]
	vmulpd	%ymm2, %ymm3, %ymm3	# s * B[..]
	vaddpd	(%r13,%rax,8), %ymm3, %ymm3	# + C[i][j..j+3]
	vmovupd	%ymm3, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lacc_vec
.Lacc_scalar:
	cmpq	%rsi, %rax
	jge	.Lacc_done
	vmovsd	(%r15,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%r13,%rax,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.Lacc_scalar
.Lacc_done:

	addq	%rbx, %r15		# &B[k+1][0]
	addq	$1, %r11		# k++
	jmp	.Lk_loop
.Lk_done:

	addq	%rbx, %r13		# &C[i+1][0]
	addq	%r12, %r14		# &A[i+1][0]
	addq	$1, %r10		# i++
	jmp	.Li_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
