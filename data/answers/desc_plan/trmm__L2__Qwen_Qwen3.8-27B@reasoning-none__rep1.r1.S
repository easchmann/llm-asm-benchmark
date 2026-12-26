	.file	"trmm.s"
	.text
	.globl	trmm
	.type	trmm, @function

trmm:
	# System V AMD64 ABI:
	# %rdi = m, %rsi = n, %xmm0 = alpha, %rdx = A, %rcx = B

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12       # r12 = m
	movq	%rsi, %rbx       # rbx = n
	movq	%rdx, %r13       # r13 = A base
	movq	%rcx, %r14       # r14 = B base
	# %xmm0 = alpha

	# Precompute strides in bytes
	movq	%r12, %r15
	shlq	$3, %r15           # r15 = m * 8 (stride for A rows in bytes)
	movq	%rbx, %rax
	shlq	$3, %rax           # rax = n * 8
	movq	%rax, %r11         # r11 = n * 8 (stride for B rows in bytes)

	movq	$0, %r10           # r10 = i (row counter)

.L_outer:
	cmpq	%r12, %r10         # i < m?
	jge	.L_end

	# j loop: j from 0 to n-1
	movq	$0, %r9            # r9 = j (col counter)

.L_j_loop:
	cmpq	%rbx, %r9          # j < n?
	jge	.L_next_i

	# Check if we can do vectorized 8-wide
	movq	%r9, %rax
	addq	$8, %rax
	cmpq	%rbx, %rax
	jg	.L_tail

	# Vectorized path: process 8 elements starting at column j
	# Compute &B[i][j]
	movq	%r10, %rax
	movq	%rbx, %rdx
	mulq	%rdx, %rax           # rax = i * n
	addq	%r9, %rax            # rax = i*n + j
	shlq	$3, %rax             # rax = (i*n+j)*8
	addq	%r14, %rax           # rax = &B[i][j]

	# Load 8 doubles from B[i][j..j+7] into ymm0
	vmovupd	(%rax), %ymm0

	# Setup k loop: k from i+1 to m-1
	movq	%r10, %rax
	addq	$1, %rax             # rax = i+1 = first k
	movq	%rax, %r8            # r8 = k

.L_k_loop:
	cmpq	%r12, %r8           # k < m?
	jge	.L_after_k

	# Load A[k][i]
	# A[k][i] is at A + (k*m + i) * 8
	movq	%r8, %rax
	movq	%r12, %rdx
	mulq	%rdx, %rax           # rax = k * m
	addq	%r10, %rax           # rax = k*m + i
	shlq	$3, %rax             # rax = (k*m+i)*8
	addq	%r13, %rax           # rax = &A[k][i]
	movsd	(%rax), %xmm1       # xmm1 = A[k][i]

	# Broadcast to ymm1
	vbroadcastsd	%xmm1, %ymm1

	# Load B[k][j..j+7]
	# B[k][j] is at B + (k*n + j) * 8
	movq	%r8, %rax
	movq	%rbx, %rdx
	mulq	%rdx, %rax           # rax = k * n
	addq	%r9, %rax            # rax = k*n + j
	shlq	$3, %rax             # rax = (k*n+j)*8
	addq	%r14, %rax           # rax = &B[k][j]
	vmovupd	(%rax), %ymm2

	# ymm0 += ymm1 * ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0

	# k++
	addq	$1, %r8
	jmp	.L_k_loop

.L_after_k:
	# Multiply ymm0 by alpha and store to B[i][j..j+7]
	vbroadcastsd	%xmm0, %ymm1   # ymm1 = alpha broadcast
	vmulpd	%ymm1, %ymm0, %ymm0

	# Store to B[i][j]
	# B[i][j] = B + (i*n + j) * 8
	movq	%r10, %rax
	movq	%rbx, %rdx
	mulq	%rdx, %rax           # rax = i * n
	addq	%r9, %rax            # rax = i*n + j
	shlq	$3, %rax             # rax = (i*n+j)*8
	addq	%r14, %rax           # rax = &B[i][j]
	vmovupd	%ymm0, (%rax)

	# j += 8
	addq	$8, %r9
	jmp	.L_j_loop

.L_tail:
	# Scalar tail: process elements from j to n-1
.L_tail_loop:
	cmpq	%rbx, %r9           # j < n?
	jge	.L_next_i

	# Process B[i][j]
	# Compute &B[i][j]
	movq	%r10, %rax
	movq	%rbx, %rdx
	mulq	%rdx, %rax           # rax = i * n
	addq	%r9, %rax            # rax = i*n+j
	shlq	$3, %rax             # rax = (i*n+j)*8
	addq	%r14, %rax           # rax = &B[i][j]
	movsd	(%rax), %xmm1       # xmm1 = B[i][j] (accumulator)

	# k loop
	movq	%r10, %rdx
	addq	$1, %rdx             # first k = i+1
	movq	%rdx, %r8            # r8 = k

.L_tail_k_loop:
	cmpq	%r12, %r8           # k < m?
	jge	.L_tail_after_k

	# Load A[k][i]
	movq	%r8, %rax
	movq	%r12, %rdx
	mulq	%rdx, %rax           # rax = k*m
	addq	%r10, %rax           # rax = k*m+i
	shlq	$3, %rax             # rax = (k*m+i)*8
	addq	%r13, %rax           # rax = &A[k][i]
	movsd	(%rax), %xmm2       # xmm2 = A[k][i]

	# Load B[k][j]
	movq	%r8, %rax
	movq	%rbx, %rdx
	mulq	%rdx, %rax           # rax = k*n
	addq	%r9, %rax            # rax = k*n+j
	shlq	$3, %rax             # rax = (k*n+j)*8
	addq	%r14, %rax           # rax = &B[k][j]
	movsd	(%rax), %xmm3

	# xmm1 += xmm2 * xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1

	addq	$1, %r8
	jmp	.L_tail_k_loop

.L_tail_after_k:
	# B[i][j] = alpha * acc
	mulsd	%xmm0, %xmm1

	# Store
	movq	%r10, %rax
	movq	%rbx, %rdx
	mulq	%rdx, %rax           # rax = i*n
	addq	%r9, %rax            # rax = i*n+j
	shlq	$3, %rax             # rax = (i*n+j)*8
	addq	%r14, %rax           # rax = &B[i][j]
	movsd	%xmm1, (%rax)

	addq	$1, %r9
	jmp	.L_tail_loop

.L_next_i:
	# i++
	addq	$1, %r10
	jmp	.L_outer

.L_end:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
