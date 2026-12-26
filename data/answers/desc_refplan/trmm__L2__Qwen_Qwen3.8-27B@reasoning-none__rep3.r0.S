	.text
	.globl	trmm
	.type	trmm, @function

trmm:
	# rdi = m, rsi = n, rdx = A, rcx = B, xmm0 = alpha
	# A is m x m unit lower triangular (row-major)
	# B is m x n (row-major), overwritten with alpha * A^T * B

	pushq	%rbx
	pushq	%r12
	subq	$16, %rsp

	# Save n since we'll modify rsi
	movq	%rsi, %r12	# r12 = n

	# Broadcast alpha to ymm0
	movsd	%xmm0, 8(%rsp)
	vmovddup	8(%rsp), %ymm0

	# Vector count: n & ~3
	andq	$-4, %r12
	movq	%r12, %rbx	# rbx = n & ~3 (vector elements count)

	# i = 0
	xorq	%r9, %r9

.Louter:
	# r9 = i
	cmpq	%rdi, %r9
	jge	.Ldone

	# Compute B row i pointer: B + 8 * n * i
	movq	%r9, %r11
	imulq	%rsi, %r11	# r11 = i * n  (rsi still = n? No, we saved n to r12 but rsi may be modified)
	# Actually rsi = n still, we didn't modify it. We only did andq on r12 copy.
	# Wait, I did: movq %rsi, %r12, then andq $-4, %r12. So rsi is still n.
	movq	%r11, %r8
	salq	$3, %r8	# r8 = i * n * 8 = byte offset into B for row i
	addq	%rcx, %r8	# r8 = B + row i

	# k loop: k = i+1 to m-1
	leaq	1(%r9), %r11	# r11 = k start
	cmpq	%rdi, %r11
	jge	.Lscale	# if k >= m, skip k loop

.Lkloop:
	# r11 = k
	# Compute A[k][i] address: A + 8 * (k * m + i)
	movq	%r11, %rax
	imulq	%rdi, %rax	# rax = k * m
	addq	%r9, %rax	# rax = k * m + i
	salq	$3, %rax	# rax = byte offset
	addq	%rdx, %rax	# rax = &A[k][i]

	# Load and broadcast A[k][i]
	vmovsd	(%rax), %xmm1
	vshufpd	$0x11, %xmm1, %xmm1, %xmm1	# [a,a,0,0]? No.
	# Actually: vmovsd loads one double into low 64 bits.
	# To broadcast to ymm:
	#   vinsertf128 $1, %xmm1, %xmm1, %ymm2
	#   This gives ymm2 = [low_double, high_double=0, low_double, high_double=0]
	#   As 64-bit: [a, 0, a, 0] -- NOT what we want
	# Better: 
	#   vmovddup is ideal but needs memory or specific form.
	# Let me use:
	#   vshufpd $0, %xmm1, %xmm1, %xmm1 -> [lo32, lo32, hi32, hi32] wrong for double
	#   
	# Correct broadcast of scalar double to ymm:
	#   Store to memory, vmovddup from memory. OR:
	#   Use vpermilpd? No.
	#   Simplest: 
	#     vmovsd to mem, vmovddup from mem
	#   Or use the stack.

	movsd	%xmm1, 0(%rsp)
	vmovddup	0(%rsp), %ymm2	# ymm2 = [a, a, a, a]

	# Now vector loop over j for row i, adding A[k][i] * B[k][j]
	# r8 = &B[i][0]
	# B row k = B + 8 * n * k
	movq	%r11, %rax
	imulq	%rsi, %rax	# rax = k * n
	salq	$3, %rax
	addq	%rcx, %rax	# rax = &B[k][0]

	# j = 0
	xorq	%r10, %r10	# r10 = j (byte offset or element index? Let's use element index)

.Lvloop:
	cmpq	%rbx, %r10	# r10 = j (element index), rbx = n & ~3
	jge	.Lscalar_k

	# Vector: B[i][j] += A[k][i] * B[k][j]
	# Load B[k][j:j+4]
	vmovupd	(%rax, %r10, 8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3
	vaddpd	(%r8, %r10, 8), %ymm3, %ymm3
	vmovupd	%ymm3, (%r8, %r10, 8)
	addq	$4, %r10
	jmp	.Lvloop

.Lscalar_k:
	# Scalar tail for this k
	cmpq	%r12, %r10	# r12 = n
	jge	.Lnext_k

.Lscalar_k_loop:
	movsd	(%rax, %r10, 8), %xmm3
	mulsd	%ymm2, %xmm3
	addsd	(%r8, %r10, 8), %xmm3
	movsd	%xmm3, (%r8, %r10, 8)
	addq	$1, %r10
	cmpq	%r12, %r10
	jl	.Lscalar_k_loop

.Lnext_k:
	addq	$1, %r11	# k++
	cmpq	%rdi, %r11
	jl	.Lkloop

.Lscale:
	# Scale row i by alpha
	# j = 0
	xorq	%r10, %r10

.Lvscale:
	cmpq	%rbx, %r10
	jge	.Lsscale
	vmulpd	%ymm0, (%r8, %r10, 8), %ymm3
	vmovupd	%ymm3, (%r8, %r10, 8)
	addq	$4, %r10
	jmp	.Lvscale

.Lsscale:
	cmpq	%r12, %r10
	jge	.Lnext_i
.Lsscale_loop:
	vmulsd	%ymm0, (%r8, %r10, 8), %xmm3
	vmovsd	%xmm3, (%r8, %r10, 8)
	addq	$1, %r10
	cmpq	%r12, %r10
	jl	.Lsscale_loop

.Lnext_i:
	addq	$1, %r9
	jmp	.Louter

.Ldone:
	addq	$16, %rsp
	popq	%r12
	popq	%rbx
	vzeroupper
	ret

	.size	trmm, .-trmm
