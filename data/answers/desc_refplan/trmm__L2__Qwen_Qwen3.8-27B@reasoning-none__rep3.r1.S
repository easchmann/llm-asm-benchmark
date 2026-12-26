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
	vmovddup	%xmm1, %ymm2	# ymm2 = [a, a, a, a]

	# Compute B row k pointer: B + 8 * n * k
	movq	%r11, %r8
	imulq	%rsi, %r8	# r8 = k * n
	salq	$3, %r8
	addq	%rcx, %r8	# r8 = &B[k][0]

	# Vector part: j from 0 to rbx (step 4)
	xorq	%r10, %r10

.Lvloop:
	cmpq	%rbx, %r10
	jge	.Lscalar_k

	# B[i][j:j+4] += A[k][i] * B[k][j:j+4]
	# r11 = &B[i][0], r8 = &B[k][0]
	vmovupd	(%r8, %r10, 8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	(%r11, %r10, 8), %ymm3, %ymm3
	vmovupd	%ymm3, (%r11, %r10, 8)
	addq	$32, %r10
	jmp	.Lvloop

.Lscalar_k:
	# Scalar tail: j from rbx to n-1 (element index)
	# r10 = rbx (byte offset equivalent, but let's use element index)
	# Actually r10 is in bytes now (stepped by 32). Let me re-do scalar in bytes.
	# After vector loop, r10 = rbx * 8 (bytes). n * 8 is total bytes.
	# Let me use byte offsets consistently.

	# Convert: r10 is already at rbx*8 bytes offset
	# Total bytes for row = n * 8
	movq	%rsi, %rax
	salq	$3, %rax	# rax = n * 8 (total bytes per row)

	cmpq	%rax, %r10
	jge	.Lnext_k

.Lscalar_k_loop:
	# Load B[k][j], multiply by A[k][i], add to B[i][j]
	# r10 is byte offset
	movsd	(%r8, %r10), %xmm3
	mulsd	%ymm2, %xmm3
	addsd	(%r11, %r10), %xmm3
	movsd	%xmm3, (%r11, %r10)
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

.Lvscale:
	cmpq	%rbx, %r10	# Wait, rbx is element count, but r10 is now in bytes from previous loop
	# Hmm, I mixed up. Let me restart the scale with byte offsets too.
	# Actually, let me just redo: r10 should be byte offset.
	# But rbx was element count. Let me convert: rbx * 8 = vector byte count
	# Let me use a different approach: just use byte offsets throughout for the scale.

	# Clear r10
	xorq	%r10, %r10

	# Vector byte count = (n & ~3) * 8 = rbx * 8
	# We have rbx = n & ~3 (element count), so byte count = rbx << 3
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
	vmulsd	%ymm0, (%r11, %r10), %xmm3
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
