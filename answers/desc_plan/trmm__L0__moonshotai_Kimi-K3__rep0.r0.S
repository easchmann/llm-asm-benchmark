	.text
	.globl	trmm
	.type	trmm, @function
# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
#
# Computes B[i][j] = alpha * (B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j])
# Outer loop ascending in i (required for in-place correctness); for each i,
# the k and j loops are interchanged (per-element k order is preserved, so
# results are bit-identical to the reference loop nest).
#
# Register use after prologue:
#   rbx = m, r12 = n, r15 = 8*m (A row stride), rbp = 8*n (B row stride)
#   rdi = vbytes = 8*(n & ~3), rsi = tail = n & 3
#   r13 = &B[i][0], r14 = &A[(i+1)*m + i], rax = i
#   ymm13 = alpha broadcast (xmm13 low lane = scalar alpha)
#   r8 = remaining k count, r9 = &B[k][0], r11 = &A[k*m + i]
#   r10 = byte offset within a row, rcx = tail counter
#   ymm1/xmm1 = broadcast A[k][i], ymm2/ymm3 = scratch
trmm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %rbx		# rbx = m
	movq	%rsi, %r12		# r12 = n
	leaq	0(,%rbx,8), %r15	# r15 = 8*m  (A row stride, bytes)
	leaq	0(,%r12,8), %rbp	# rbp = 8*n  (B row stride, bytes)

	movq	%rsi, %rdi
	andq	$-4, %rdi
	shlq	$3, %rdi		# rdi = vbytes = 8*(n & ~3)
	andq	$3, %rsi		# rsi = tail = n & 3

	movq	%rcx, %r13		# r13 = &B[0][0]
	leaq	(%rdx,%r15), %r14	# r14 = &A[(0+1)*m + 0]

	vpbroadcastq %xmm0, %ymm13	# ymm13 = {alpha,alpha,alpha,alpha} (AVX2)

	xorl	%eax, %eax		# i = 0

.Li_loop:
	leaq	-1(%rbx), %r8
	subq	%rax, %r8		# r8 = m - 1 - i  (number of k values)
	leaq	(%r13,%rbp), %r9	# r9 = &B[i+1][0]
	movq	%r14, %r11		# r11 = &A[(i+1)*m + i]

	testq	%r8, %r8
	je	.Lscale_row		# empty k range (last row / m == 1)

.Lk_loop:
	vbroadcastsd (%r11), %ymm1	# ymm1 = A[k*m + i] in all lanes

	# Vector phase: B[i][j..j+3] += A[k][i] * B[k][j..j+3]
	xorl	%r10d, %r10d
.Lk_vec:
	cmpq	%rdi, %r10
	jae	.Lk_tail
	vmovupd	(%r13,%r10), %ymm2	# B[i][j..j+3]
	vmovupd	(%r9,%r10), %ymm3	# B[k][j..j+3]
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%r10)
	addq	$32, %r10
	jmp	.Lk_vec

	# Scalar tail: up to 3 leftover columns
.Lk_tail:
	movq	%rsi, %rcx
	testq	%rcx, %rcx
	je	.Lk_next
.Lk_tail_loop:
	vmovsd	(%r9,%r10), %xmm3	# B[k][j]
	vmulsd	%xmm1, %xmm3, %xmm3	# low lane of xmm1 = A[k][i]
	vaddsd	(%r13,%r10), %xmm3, %xmm3
	vmovsd	%xmm3, (%r13,%r10)
	addq	$8, %r10
	decq	%rcx
	jne	.Lk_tail_loop

.Lk_next:
	addq	%r15, %r11		# next k: A[(k+1)*m + i]
	addq	%rbp, %r9		# next k: B[k+1][0]
	decq	%r8
	jne	.Lk_loop

	# Scale row i by alpha: B[i][:] = alpha * B[i][:]
.Lscale_row:
	xorl	%r10d, %r10d
.Ls_vec:
	cmpq	%rdi, %r10
	jae	.Ls_tail
	vmovupd	(%r13,%r10), %ymm2
	vmulpd	%ymm13, %ymm2, %ymm2
	vmovupd	%ymm2, (%r13,%r10)
	addq	$32, %r10
	jmp	.Ls_vec

.Ls_tail:
	movq	%rsi, %rcx
	testq	%rcx, %rcx
	je	.Ls_done
.Ls_tail_loop:
	vmovsd	(%r13,%r10), %xmm2
	vmulsd	%xmm13, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13,%r10)
	addq	$8, %r10
	decq	%rcx
	jne	.Ls_tail_loop

.Ls_done:
	addq	%rbp, %r13		# r13 = &B[i+1][0]
	leaq	8(%r14,%r15), %r14	# r14 += 8*(m+1): A[(i+2)*m + (i+1)]
	incq	%rax
	cmpq	%rbx, %rax
	jb	.Li_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
