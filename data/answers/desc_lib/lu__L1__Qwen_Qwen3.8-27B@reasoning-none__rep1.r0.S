	.file	"lu.s"
	.text
	.globl	lu
	.type	lu, @function
	.p2align	4

lu:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	pushq	%rax
	pushq	%rdi
	pushq	%rsi
	pushq	%rdx
	movq	%rdi, %r15		# r15 = n
	movq	%rsi, %r14		# r14 = A
	movq	%rdx, %r13		# r13 = ipiv
	# info
	# We'll use %r12 for info (0 or column+1)
	movl	$0, %r12d

	# Outer loop: k from 0 to n-1
	# We'll use %rbx for k
	movl	$0, %ebx

.Louter:
	# Find pivot: smallest row i >= k with max |A[i][k]|
	# rbp = current best index (initially k)
	movl	%ebx, %ebp
	# current best abs value: use xmm0
	# Load A[k][k]
	# address = A + (k*n + k) * 8
	movq	%r15, %rax
	imulq	%rbx, %rax
	# %rax = k*n
	addq	%rbx, %rax		# %rax = k*n + k
	lea	(%r14, %rax, 8), %rax	# pointer to A[k][k]
	movsd	(%rax), %xmm0
	# abs
	andpd	%xmm0, %xmm0	# actually abs via mask
	movapd	%xmm0, %xmm1
	# Use mask: 0x7FFFFFFF7FFFFFFF
	movl	$0x7FFFFFFF, %eax
	movl	$0x7FFFFFFF, %ecx
	# Actually simpler: use andpd with a constant
	# Load constant 0x7FFFFFFF7FFFFFFF
	# We can use: xorpd to get 0, then... let's use a different approach
	# abs: if negative, negate
	comisd	%xmm0, %xmm0
	jnl	.Labs0
	movsd	(, %rax, 0), %xmm0  # reload? No, we lost it. Let me restructure.
.Labs0:
	# Let me redo this more carefully.
	# I'll compute abs by: if val < 0, val = -val
	# But I need the value. Let me use:
	# movsd val into xmm, then andpd with mask
	# Constant 0x7FFFFFFF7FFFFFFF in memory:
	# Actually, I'll use: 
	#   comisd val, val -> sets SF if val < 0
	#   jnl .Lskipneg
	#   negsd val, val
	#   .Lskipneg:

	# Let me restart the pivot search more carefully.
	# I'll use a sub-loop.

	# Initialize: best = k, best_abs = |A[k][k]|
	# Load A[k][k]
	movq	%r15, %rax
	imulq	%rbx, %rax
	addq	%rbx, %rax
	lea	(%r14, %rax, 8), %rax
	movsd	(%rax), %xmm0
	# abs
	comisd	%xmm0, %xmm0
	jnl	.Lnoabs
	movsd	(%rax), %xmm0
	negsd	%xmm0, %xmm0
.Lnoabs:
	movapd	%xmm0, %xmm1	# xmm1 = best_abs

	# Loop i from k+1 to n-1
	movl	%ebx, %ecx
	incl	%ecx
	movl	%r15d, %edx		# n

.Linner:
	cmpl	%edx, %ecx
	jge	.Ldonepivot
	# i = %ecx
	# Load A[i][k]
	# addr = A + (i*n + k)*8
	movq	%r15, %rax
	imulq	%rcx, %rax
	addq	%rbx, %rax
	lea	(%r14, %rax, 8), %rax
	movsd	(%rax), %xmm2
	# abs
	comisd	%xmm2, %xmm2
	jnl	.Lnoabs2
	movsd	(%rax), %xmm2
	negsd	%xmm2, %xmm2
.Lnoabs2:
	# if abs > best_abs, update
	comisd	%xmm1, %xmm2
	jbe	.Lnexti
	movl	%ecx, %ebp		# new best index
	movapd	%xmm2, %xmm1	# new best_abs
.Lnexti:
	incl	%ecx
	jmp	.Linner
.Ldonepivot:
	# %ebp = p (pivot row index)
	# Store ipiv[k] = p
	movq	%rbp, %rax
	movq	%rax, (%r13, %rbx, 8)

	# Check if A[p][k] != 0
	# Load A[p][k]
	movq	%r15, %rax
	imulq	%rbp, %rax
	addq	%rbx, %rax
	lea	(%r14, %rax, 8), %rax
	movsd	(%rax), %xmm3
	comisd	%xmm3, %xmm3	# compare with 0.0
	jne	.Lhaspivot

	# A[p][k] == 0
	# if info == 0, info = k+1
	testl	%r12d, %r12d
	jne	.Lskipinfo
	movl	%ebx, %r12d
	incl	%r12d
.Lskipinfo:
	# Skip row swap and division
	# Still need to do the update step? 
	# Looking at the pseudocode: the update (A[i][j] -= A[i][k]*A[k][j]) is outside the if/else
	# So we do it regardless.
	jmp	.Ldoupdate

.Lhaspivot:
	# Swap rows k and p
	# For j from 0 to n-1: swap A[k][j] and A[p][j]
	movl	$0, %ecx
	movl	%r15d, %edx

.Lswap:
	cmpl	%edx, %ecx
	jge	.Lswapskip
	# j = %ecx
	# addr_k = A + (k*n + j)*8
	# addr_p = A + (p*n + j)*8
	movq	%r15, %rax
	imulq	%rbx, %rax
	addq	%rcx, %rax
	lea	(%r14, %rax, 8), %rax

	movq	%r15, %rax2
	# Can't use rax2 in AT&T. Let me use a different register.
	# I'll use r11 for the second address computation. But r11 isn't saved. Let me push more regs or restructure.
	# Actually, I can compute both addresses and swap.
	# Let me use a different approach: compute addr_p using a temporary.
	# I'll save rax, compute addr_p, then swap.
	movq	%rax, %r11
	movq	%r15, %rax
	imulq	%rbp, %rax
	addq	%rcx, %rax
	lea	(%r14, %rax, 8), %rax

	movsd	(%r11), %xmm4
	movsd	(%rax), %xmm5
	movsd	%xmm4, (%rax)
	movsd	%xmm5, (%r11)

	incl	%ecx
	jmp	.Lswap
.Lswapskip:
	# Now compute factor = A[k][k] (after swap, this is the pivot)
	# Load A[k][k]
	movq	%r15, %rax
	imulq	%rbx, %rax
	addq	%rbx, %rax
	lea	(%r14, %rax, 8), %rax
	movsd	(%rax), %xmm3

	# For each row i from k+1 to n-1: A[i][k] /= A[k][k]
	movl	%ebx, %ecx
	incl	%ecx
	movl	%r15d, %edx

.Ldivloop:
	cmpl	%edx, %ecx
	jge	.Ldonediv
	# addr = A + (i*n + k)*8
	movq	%r15, %rax
	imulq	%rcx, %rax
	addq	%rbx, %rax
	lea	(%r14, %rax, 8), %rax
	movsd	(%rax), %xmm4
	divsd	%xmm3, %xmm4
	movsd	%xmm4, (%rax)
	incl	%ecx
	jmp	.Ldivloop
.Ldonediv:

.Ldoupdate:
	# For each row i from k+1 to n-1:
	#   For each column j from k+1 to n-1:
	#     A[i][j] -= A[i][k] * A[k][j]
	movl	%ebx, %ecx
	incl	%ecx
	movl	%r15d, %r10d

.Lrowloop:
	cmpl	%r10d, %ecx
	jge	.Lcolouterdone
	# i = %ecx
	# Load A[i][k] into a variable
	# addr_ik = A + (i*n + k)*8
	movq	%r15, %rax
	imulq	%rcx, %rax
	addq	%rbx, %rax
	lea	(%r14, %rax, 8), %rax
	movsd	(%rax), %xmm4

	# Inner column loop j from k+1 to n-1
	movl	%ebx, %r11d
	incl	%r11d

.Lcollloop:
	cmpl	%r10d, %r11d
	jge	.Lnextr
	# j = %r11d
	# Load A[k][j]
	# addr_kj = A + (k*n + j)*8
	movq	%r15, %rax
	imulq	%rbx, %rax
	addq	%r11, %rax
	lea	(%r14, %rax, 8), %rax
	movsd	(%rax), %xmm5

	# Load A[i][j]
	# addr_ij = A + (i*n + j)*8
	movq	%r15, %rax
	imulq	%rcx, %rax
	addq	%r11, %rax
	lea	(%r14, %rax, 8), %rax
	movsd	(%rax), %xmm6

	# A[i][j] -= A[i][k] * A[k][j]
	mulsd	%xmm5, %xmm4
	subsd	%xmm4, %xmm6
	movsd	%xmm6, (%rax)

	incl	%r11d
	jmp	.Lcollloop
.Lnextr:
	incl	%ecx
	jmp	.Lrowloop
.Lcolouterdone:

	# Next k
	incl	%ebx
	cmpl	%r15d, %ebx
	jl	.Louter

	# Return info in %rax
	movl	%r12d, %eax

	# Pop stack
	popl	%rdx
	popl	%rsi
	popl	%rdi
	popl	%rax
	popl	%rbx
	popl	%rbp
	popl	%r12
	popl	%r13
	popl	%r14
	popl	%r15
	ret
	.size	lu, .-lu
	.section	.note.GNU-stack,"",@progbits
