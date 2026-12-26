	.file	"heat3d.S"
	.text
	.globl	heat3d
	.type	heat3d, @function
	.p2align	4

heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
	movq	%rdi, %r15		# r15 = tsteps
	shlq	$1, %r15		# r15 = 2 * tsteps (half-steps)
	movq	%rsi, %r14		# r14 = n

	# Save original n for later use
	# Compute stride_i = n*n*8 bytes
	movq	%r14, %rax
	imulq	%r14, %rax		# rax = n*n
	shlq	$3, %rax		# rax = n*n*8
	movq	%rax, %rbx		# rbx = stride_i

	# Compute stride_j = n*8 bytes
	movq	%r14, %rax
	shlq	$3, %rax		# rax = n*8
	movq	%rax, %r12		# r12 = stride_j

	# Broadcast 0.125
	vmovsd	.LC0(%rip), %xmm0
	vbroadcastss	%xmm0, %ymm15	# ymm15 = 0.125

	# r13 = source base (initially A)
	# r12 was stride_j... let me use different regs
	# Let me re-plan registers:
	# r14 = n
	# r15 = half-steps remaining
	# rbx = stride_i = n*n*8
	# r12 = stride_j = n*8
	# r13 = source base pointer
	# r11 = dest base pointer (was rcx)
	# r8 = i, r9 = j
	# r10 = center line pointer (source + offset)
	# rbp = dest line pointer
	# rax, rdx, rcx, rsi, rdi are scratch

	movq	%rdx, %r13		# r13 = source base
	movq	%rcx, %r11		# r11 = dest base

.Lhalfstep:
	cmpq	$0, %r15
	je	.Ldone

	decq	%r15

	# Loop i from 1 to n-2
	movq	$1, %r8
	movq	%r14, %rax
	decq	%rax
	decq	%rax			# rax = n-2

.Liloop:
	cmpq	%r8, %rax
	jg	.Lilend
	addq	$1, %r8

	# Loop j from 1 to n-2
	movq	$1, %r9
	movq	%r14, %rax
	decq	%rax
	decq	%rax			# rax = n-2

.Ljloop:
	cmpq	%r9, %rax
	jg	.Ljend
	addq	$1, %r9

	# Compute byte offset for (i, j, 0)
	movq	%r8, %rax
	imulq	%r14, %rax		# rax = i*n
	addq	%r9, %rax		# rax = i*n + j
	imulq	%r14, %rax		# rax = (i*n+j)*n
	shlq	$3, %rax		# rax = byte offset

	# Source center line: r13 + offset
	movq	%r13, %r10
	addq	%rax, %r10		# r10 = &src[i][j][0]

	# Dest center line: r11 + offset
	movq	%r11, %rbp
	addq	%rax, %rbp		# rbp = &dst[i][j][0]

	# Vector part: k from 1 to min(n-2, 1+((n-2)&-4)-1) in steps of 4
	# Vector end: k_vec_end = 1 + ((n-2) & -4)
	movq	%r14, %rax
	decq	%rax
	decq	%rax			# rax = n-2
	andq	$-4, %rax		# rax = (n-2) & -4
	addq	$1, %rax		# rax = vector end (exclusive upper bound for k)

	movq	$1, %rcx		# rcx = k
	movq	%r14, %rdx
	decq	%rdx			# rdx = n-1 (scalar end, exclusive)

.Lvecloop:
	cmpq	%rax, %rcx
	jge	.Lscalarmode

	# c = &src[i][j][k] = r10 + 8*k
	leaq	(%r10, %rcx, 8), %rax	# rax = &src[i][j][k]

	# d_i = src[i+1][j][k] - 2*src[i][j][k] + src[i-1][j][k]
	# src[i+1][j][k] = r10 + stride_i + 8*k = rax + stride_i
	# src[i-1][j][k] = r10 - stride_i + 8*k = rax - stride_i
	vmovupd	(%rax), %ymm2		# ymm2 = c = A[i][j][k..k+3]
	leaq	(%rax, %rbx, 1), %rdx	# rdx = &A[i+1][j][k]
	vmovupd	(%rdx), %ymm3		# ymm3 = A[i+1][j][k..k+3]
	leaq	(%rax, %rbx, -1), %rdx	# rdx = &A[i-1][j][k]
	vmovupd	(%rdx), %ymm4		# ymm4 = A[i-1][j][k..k+3]

	# d_i = ymm3 - 2*ymm2 + ymm4
	vaddpd	%ymm3, %ymm4, %ymm1		# ymm1 = A[i+1]+A[i-1]
	vaddpd	%ymm2, %ymm2, %ymm0		# ymm0 = 2*c
	vsubpd	%ymm0, %ymm1, %ymm1		# ymm1 = d_i

	# d_j = src[i][j+1][k] - 2*c + src[i][j-1][k]
	# src[i][j+1][k] = r10 + stride_j + 8*k = rax + stride_j
	# src[i][j-1][k] = r10 - stride_j + 8*k = rax - stride_j
	leaq	(%rax, %r12, 1), %rdx	# rdx = &A[i][j+1][k]
	vmovupd	(%rdx), %ymm3		# ymm3 = A[i][j+1][k..k+3]
	leaq	(%rax, %r12, -1), %rdx	# rdx = &A[i][j-1][k]
	vmovupd	(%rdx), %ymm4		# ymm4 = A[i][j-1][k..k+3]

	# d_j = ymm3 - 2*ymm2 + ymm4
	vaddpd	%ymm3, %ymm4, %ymm1		# ymm1 = A[j+1]+A[j-1]
	vsubpd	%ymm0, %ymm1, %ymm1		# ymm1 = d_j (ymm0 still 2*c)

	# d_k = src[i][j][k+1] - 2*c + src[i][j][k-1]
	# src[i][j][k+1] = rax + 8
	# src[i][j][k-1] = rax - 8
	leaq	(%rax, 8), %rdx		# rdx = &A[i][j][k+1]
	vmovupd	(%rdx), %ymm3		# ymm3 = A[i][j][k+1..k+4]
	leaq	(%rax, -8), %rdx		# rdx = &A[i][j][k-1]
	vmovupd	(%rdx), %ymm4		# ymm4 = A[i][j][k-1..k+2]

	# d_k = ymm3 - 2*ymm2 + ymm4
	vaddpd	%ymm3, %ymm4, %ymm1		# ymm1 = A[k+1]+A[k-1]
	vsubpd	%ymm0, %ymm1, %ymm1		# ymm1 = d_k

	# Wait, I lost d_i and d_j. I need to accumulate them.
	# Let me redo this properly.

	# I need to keep d_i, d_j, d_k and sum them with weights.
	# result = c + 0.125*(d_i + d_j + d_k)
	# = c + 0.125*d_i + 0.125*d_j + 0.125*d_k

	# Let me recompute all three and accumulate.

	# Actually, let me restart the vector computation more carefully.

	# c is in ymm2, 2*c in ymm0
	# Load and compute each difference term, accumulate into a sum vector

	# Start with sum = 0
	vxorpd	%ymm5, %ymm5, %ymm5		# ymm5 = 0 (accumulator)

	# d_i
	leaq	(%rax, %rbx, 1), %rdx	# &A[i+1][j][k]
	vmovupd	(%rdx), %ymm3
	leaq	(%rax, %rbx, -1), %rdx	# &A[i-1][j][k]
	vmovupd	(%rdx), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm1		# ymm1 = A[i+1]+A[i-1]
	vsubpd	%ymm0, %ymm1, %ymm1		# ymm1 = d_i
	vaddpd	%ymm1, %ymm5, %ymm5		# ymm5 += d_i

	# d_j
	leaq	(%rax, %r12, 1), %rdx	# &A[i][j+1][k]
	vmovupd	(%rdx), %ymm3
	leaq	(%rax, %r12, -1), %rdx	# &A[i][j-1][k]
	vmovupd	(%rdx), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm1		# ymm1 = A[j+1]+A[j-1]
	vsubpd	%ymm0, %ymm1, %ymm1		# ymm1 = d_j
	vaddpd	%ymm1, %ymm5, %ymm5		# ymm5 += d_j

	# d_k
	leaq	(%rax, 8), %rdx		# &A[i][j][k+1]
	vmovupd	(%rdx), %ymm3
	leaq	(%rax, -8), %rdx		# &A[i][j][k-1]
	vmovupd	(%rdx), %ymm4
	vaddpd	%ymm3, %ymm4, %ymm1		# ymm1 = A[k+1]+A[k-1]
	vsubpd	%ymm0, %ymm1, %ymm1		# ymm1 = d_k
	vaddpd	%ymm1, %ymm5, %ymm5		# ymm5 += d_k

	# result = c + 0.125 * ymm5
	vmulpd	%ymm15, %ymm5, %ymm5		# ymm5 = 0.125 * sum
	vaddpd	%ymm2, %ymm5, %ymm5		# ymm5 = c + 0.125*sum

	# Store to dst[i][j][k..k+3]
	leaq	(%rbp, %rcx, 8), %rdx	# rdx = &dst[i][j][k]
	vmovupd	%ymm5, (%rdx)

	addq	$4, %rcx
	jmp	.Lvecloop

.Lscalarmode:
	cmpq	%rdx, %rcx
	jge	.Ljend

	# Scalar part: k from rcx to n-2
	# c = &src[i][j][k] = r10 + 8*rcx
	leaq	(%r10, %rcx, 8), %rax	# rax = &src[i][j][k]

	# c
	movsd	(%rax), %xmm2
	movsd	(%rax), %xmm0
	addsd	%xmm2, %xmm0		# xmm0 = 2*c

	# d_i
	leaq	(%rax, %rbx, 1), %rdx
	movsd	(%rdx), %xmm3
	leaq	(%rax, %rbx, -1), %rdx
	movsd	(%rdx), %xmm4
	addsd	%xmm3, %xmm4		# xmm4 = A[i+1]+A[i-1]
	subsd	%xmm0, %xmm4		# xmm4 = d_i

	# d_j
	leaq	(%rax, %r12, 1), %rdx
	movsd	(%rdx), %xmm3
	leaq	(%rax, %r12, -1), %rdx
	movsd	(%rdx), %xmm4
	addsd	%xmm3, %xmm4		# xmm4 = A[j+1]+A[j-1]
	subsd	%xmm0, %xmm4		# xmm4 = d_j
	# Accumulate
	addsd	%xmm4, %xmm1		# Wait, xmm1 might not be initialized. Let me use xmm5.
	# Let me use a cleaner scalar approach

	# Actually, let me redo scalar part cleanly:
	# sum = 0
	movsd	(%rax), %xmm5		# xmm5 = c
	movsd	(%rax), %xmm0
	addsd	%xmm5, %xmm0		# xmm0 = 2*c

	# d_i
	leaq	(%rax, %rbx, 1), %rdx
	movsd	(%rdx), %xmm3
	leaq	(%rax, %rbx, -1), %rdx
	movsd	(%rdx), %xmm4
	addsd	%xmm3, %xmm4		# xmm4 = A[i+1]+A[i-1]
	subsd	%xmm0, %xmm4		# xmm4 = d_i
	movsd	%xmm4, %xmm1		# xmm1 = sum so far

	# d_j
	leaq	(%rax, %r12, 1), %rdx
	movsd	(%rdx), %xmm3
	leaq	(%rax, %r12, -1), %rdx
	movsd	(%rdx), %xmm4
	addsd	%xmm3, %xmm4		# xmm4 = A[j+1]+A[j-1]
	subsd	%xmm0, %xmm4		# xmm4 = d_j
	addsd	%xmm4, %xmm1		# xmm1 += d_j

	# d_k
	leaq	(%rax, 8), %rdx
	movsd	(%rdx), %xmm3
	leaq	(%rax, -8), %rdx
	movsd	(%rdx), %xmm4
	addsd	%xmm3, %xmm4		# xmm4 = A[k+1]+A[k-1]
	subsd	%xmm0, %xmm4		# xmm4 = d_k
	addsd	%xmm4, %xmm1		# xmm1 += d_k

	# result = c + 0.125 * xmm1
	mulsd	.LC0(%rip), %xmm1		# xmm1 = 0.125 * sum
	addsd	%xmm5, %xmm1		# xmm1 = c + 0.125*sum

	# Store to dst[i][j][k]
	leaq	(%rbp, %rcx, 8), %rdx
	movsd	%xmm1, (%rdx)

	addq	$1, %rcx
	jmp	.Lscalarmode

.Ljend:
	jmp	.Liloop

.Lilend:
	# Swap source and dest
	movq	%r13, %rax
	movq	%r11, %r13
	movq	%rax, %r11
	jmp	.Lhalfstep

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

.size heat3d, .-heat3d

	.section .rodata
.LC0:
	.long	1065353216
	.section .text
