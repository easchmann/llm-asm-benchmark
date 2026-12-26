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
	# %xmm0 = alpha, keep it

	# Precompute strides in bytes
	leaq	(%r12,%r12,4), %r15   # r15 = m * 5? No, I need m*8 and n*8
	# m*8:
	movq	%r12, %rax
	shlq	$3, %rax             # rax = m * 8
	movq	%rax, %r15           # r15 = m8 (stride for A rows in bytes)
	movq	%rbx, %rax
	shlq	$3, %rax             # rax = n * 8
	movq	%rax, %r11           # r11 = n8 (stride for B rows in bytes)

	# Outer loop: i from 0 to m-1
	movq	$0, %r15             # wait, r15 was m8. Let me use different regs.

	# Let me use:
	# r15 = m8 (A row stride)
	# r11 = n8 (B row stride)  
	# r10 = i (row counter)
	# r9  = j (col counter, in elements)
	# r8  = scratch
	# r10 = i
	# r9  = j
	# rax = scratch
	# rbx = n
	# r12 = m
	# r13 = A
	# r14 = B
	# xmm0 = alpha
	# ymm0 = accumulator for 8 doubles
	# ymm1 = temp for 8 doubles
	# xmm1 = scalar A[k][i]

	# Recompute strides with different approach
	movq	%r12, %rax
	shlq	$3, %rax             # rax = m*8
	movq	%rax, %r15           # r15 = m8
	movq	%rbx, %rax
	shlq	$3, %rax             # rax = n*8
	movq	%rax, %r11           # r11 = n8

	movq	$0, %r10             # i = 0

.L_outer:
	cmpq	%r12, %r10           # i < m?
	jge	.L_end

	# Compute B_i_base = B + i * n8
	movq	%r10, %rax
	movq	%r11, %rdx
	mulq	%rdx, %rax           # rax = i * n8
	addq	%r14, %rax           # rax = B_i_base

	# Compute A_col_base_offset = i * 8 (since A[k][i] is at k*m + i, byte offset = (k*m+i)*8 = k*m8 + i*8)
	movq	%r10, %rdx
	shlq	$3, %rdx             # rdx = i * 8

	# j loop: j from 0 to n-1
	movq	$0, %r9              # j = 0

.L_j_loop:
	cmpq	%rbx, %r9            # j < n?
	jge	.L_next_i

	# Check if we can do vectorized 8-wide
	movq	%r9, %rax
	addq	$8, %rax
	cmpq	%rbx, %rax
	jg	.L_tail

	# Vectorized path: process 8 elements starting at column j
	# j_byte_offset = j * 8
	movq	%r9, %rax
	shlq	$3, %rax             # rax = j * 8

	# Load B[i][j..j+7] into ymm0
	lea	(%r14,%rax), %rax     # rax = B_i_base + j*8 = B + i*n8 + j*8... 
	# Wait, r14 is B base. B[i][j] = B + i*n8 + j*8
	# We already have B_i_base = r14 + i*n8 in... no, we computed it in rax earlier but overwrote.
	# Let me recompute: B_i_base = r14 + i*n8
	movq	%r10, %rdx
	movq	%r11, %rcx
	mulq	%rcx, %rdx           # rdx = i * n8
	addq	%r14, %rdx           # rdx = B_i_base
	# B[i][j] = B_i_base + j*8
	movq	%r9, %rax
	shlq	$3, %rax             # rax = j*8
	addq	%rdx, %rax           # rax = &B[i][j]

	# Load 8 doubles from B[i][j..j+7] into ymm0
	vmovupd	(%rax), %ymm0

	# Setup k loop: k from i+1 to m-1
	movq	%r10, %rax
	addq	$1, %rax             # rax = i+1 = first k
	movq	%rax, %r8            # r8 = k

	# A_addr = A + (k*m + i)*8 = A + k*m8 + i*8
	movq	%r8, %rcx
	movq	%r15, %rdx
	mulq	%rdx, %rcx           # rcx = k * m8
	addq	%r13, %rcx           # rcx = A_base + k*m8
	addq	%rdx, %rcx           # wait, we need to add i*8. But rdx was used. Let me save i*8.
	# Let me redo: 
	# i8 = i * 8 (computed earlier as rdx before it was overwritten)
	# Let me recompute i*8
	movq	%r10, %rdx
	shlq	$3, %rdx             # rdx = i*8
	addq	%rdx, %rcx           # rcx = A_base + k*m8 + i*8 = &A[k][i]

	# B_k_base = B + k*n8 + j*8
	movq	%r8, %rax
	movq	%r11, %rdx
	mulq	%rdx, %rax           # rax = k * n8
	addq	%r14, %rax           # rax = B_base + k*n8
	addq	%rdx, %rax           # wait, rdx = i*8, not j*8. 
	# I need j*8 for the B address. Let me save j*8.
	# This is getting complicated. Let me use a cleaner approach.

	# Let me simplify by precomputing addresses more carefully.
	# For fixed i and j:
	#   A_ptr for k: starts at A + (i+1)*m8 + i*8, increments by m8
	#   B_ptr for k: starts at B + (i+1)*n8 + j*8, increments by n8

	# Save j*8
	movq	%r9, %r15
	shlq	$3, %r15             # r15 = j*8 (overwriting m8, but we don't need m8 anymore for this j chunk)
	# Actually we need m8 for A pointer increments. Let me use a different register.
	# Let me use r16? No, only r8-r15 are general purpose. 
	# Let me reorganize. I'll save m8 and n8 in memory or recompute.
	# Simpler: just recompute addresses each iteration of k. Performance is acceptable for correctness.

	# K loop:
	# k from i+1 to m-1
	movq	%r10, %rax
	addq	$1, %rax             # first k = i+1
	movq	%rax, %r8            # r8 = k

.L_k_loop:
	cmpq	%r12, %r8            # k < m?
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
	vduppd	%xmm0, %ymm1       # ymm1 = alpha broadcast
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
	cmpq	%rbx, %r9            # j < n?
	jge	.L_next_i

	# Process B[i][j]
	# acc = B[i][j]
	movq	%r10, %rax
	movq	%rbx, %rdx
	mulq	%rdx, %rax           # rax = i*n
	addq	%r9, %rax            # rax = i*n+j
	shlq	$3, %rax             # rax = (i*n+j)*8
	addq	%r14, %rax           # rax = &B[i][j]
	movsd	(%rax), %xmm1       # xmm1 = B[i][j] (accumulator)

	# k loop
	movq	%r10, %rdx
	addq	$1, %rdx             # first k = i+1
	movq	%rdx, %r8            # r8 = k

.L_tail_k_loop:
	cmpq	%r12, %r8            # k < m?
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
	popl	%r15
	popl	%r14
	popl	%r13
	popl	%r12
	popl	%rbx
	ret
	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
