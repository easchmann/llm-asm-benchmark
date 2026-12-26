	.text
	.globl	trmm
	.type	trmm, @function

trmm:
	# rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
	# A is m x m unit lower triangular (row-major)
	# B is m x n (row-major), overwritten with alpha * A^T * B

	pushq	%rbx
	pushq	%r12

	# r12 = n
	movq	%rsi, %r12

	# Vector count: n & ~3
	andq	$-4, %r12
	movq	%r12, %rbx	# rbx = n & ~3 (vector elements count)

	# Broadcast alpha to ymm0
	# xmm0 contains alpha in low 64 bits
	vmovddup	%xmm0, %ymm0

	# i = 0
	xorq	%r9, %r9

.Louter:
	# r9 = i
	cmpq	%rdi, %r9
	jge	.Ldone

	# Compute B row i pointer: B + 8 * n * i
	# rsi still holds n (we only copied to r12)
	movq	%r9, %r11
	imulq	%rsi, %r11	# r11 = i * n
	salq	$3, %r11	# r11 = i * n * 8
	addq	%rcx, %r11	# r11 = B + row i (byte pointer)

	# k loop: k = i+1 to m-1
	leaq	1(%r9), %r11	# r11 = k start
	cmpq	%rdi, %r11
	jge	.Lscale

.Lkloop:
	# r11 = k
	# Compute A[k][i] address: A + 8 * (k * m + i)
	movq	%r11, %rax
	imulq	%rdi, %rax	# rax = k * m
	addq	%r9, %rax	# rax = k * m + i
	salq	$3, %rax	# rax = byte offset
	addq	%rdx, %rax	# rax = &A[k][i]

	# Load A[k][i] and broadcast to ymm2
	vmovsd	(%rax), %xmm1
	vbroadcastsd	%xmm1, %ymm2	# ymm2 = [a, a, a, a]

	# Compute B row k pointer: B + 8 * n * k
	movq	%r11, %r8
	imulq	%rsi, %r8	# r8 = k * n
	salq	$3, %r8
	addq	%rcx, %r8	# r8 = &B[k][0]

	# Vector part: j from 0 to rbx (step 4)
	# r10 will be byte offset
	xorq	%r10, %r10
	# rbx is element count, so max byte offset for vector is rbx * 8
	movq	%rbx, %rax
	salq	$3, %rax	# rax = rbx * 8 (byte limit for vector part)

.Lvloop:
	cmpq	%rax, %r10
	jge	.Lscalar_k

	# B[i][j:j+4] += A[k][i] * B[k][j:j+4]
	# r11 = &B[i][0], r8 = &B[k][0]
	vmovupd	(%r8, %r10), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	(%r11, %r10), %ymm3, %ymm3
	vmovupd	%ymm3, (%r11, %r10)
	addq	$32, %r10
	jmp	.Lvloop

.Lscalar_k:
	# Scalar tail: from r10 to n*8 bytes
	# r10 is byte offset, total bytes for row = n * 8
	movq	%rsi, %rax
	salq	$3, %rax	# rax = n * 8 (total bytes per row)

	cmpq	%rax, %r10
	jge	.Lnext_k

.Lscalar_k_loop:
	# Load B[k][j], multiply by A[k][i], add to B[i][j]
	# r10 is byte offset
	vmovsd	(%r8, %r10), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%r11, %r10), %xmm3, %xmm3
	vmovsd	%xmm3, (%r11, %r10)
	addq	$8, %r10
	cmpq	%rax, %r10
	jb	.Lscalar_k_loop

.Lnext_k:
	addq	$1, %r11	# k++
	cmpq	%rdi, %r11
	jl	.Lkloop

.Lscale:
	# Scale row i by alpha
	# r11 = &B[i][0]
	# Vector part
	xorq	%r10, %r10
	movq	%rbx, %r13
	salq	$3, %r13	# r13 = vector byte count

.Lvscale2:
	cmpq	%r13, %r10
	jge	.Lsscale
	vmulpd	%ymm0, (%r11, %r10), %ymm3
	vmovupd	%ymm3, (%r11, %r10)
	addq	$32, %r10
	jmp	.Lvscale2

.Lsscale:
	# Scalar tail
	movq	%rsi, %rax
	salq	$3, %rax	# rax = n * 8

	cmpq	%rax, %r10
	jge	.Lnext_i

.Lsscale_loop:
	vmulsd	%xmm0, (%r11, %r10), %xmm3
	vmovsd	%xmm3, (%r11, %r10)
	addq	$8, %r10
	cmpq	%rax, %r10
	jb	.Lsscale_loop

.Lnext_i:
	addq	$1, %r9
	jmp	.Louter

.Ldone:
	popq	%r12
	popq	%rbx
	vzeroupper
	ret

	.size	trmm, .-trmm
