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
	movq	%rdi, %r15		# r15 = n
	movq	%rsi, %r14		# r14 = A
	movq	%rdx, %r13		# r13 = ipiv
	movl	$0, %r12d		# r12 = info = 0
	movl	$0, %ebx		# rbx = k = 0

.Louter:
	# Find pivot: smallest row i >= k with max |A[i][k]|
	movl	%ebx, %ebp		# rbp = p = k (best row)
	
	# Load A[k][k] and compute abs
	movq	%r15, %rax
	imulq	%rbx, %rax
	addq	%rbx, %rax
	lea	(%r14, %rax, 8), %rax
	movsd	(%rax), %xmm0
	movapd	%xmm0, %xmm1
	# abs of xmm0: use mask trick
	# We'll use comisd to check sign
	comisd	%xmm0, %xmm0
	jnl	.Labs0
	negsd	%xmm0, %xmm0
.Labs0:
	movapd	%xmm0, %xmm1	# xmm1 = best_abs = |A[k][k]|
	
	# Loop i from k+1 to n-1
	movl	%ebx, %ecx
	incl	%ecx
	movl	%r15d, %edx		# edx = n

.Linner:
	cmpl	%edx, %ecx
	jge	.Ldonepivot
	# i = %ecx
	# Load A[i][k]
	movq	%r15, %rax
	imulq	%rcx, %rax
	addq	%rbx, %rax
	lea	(%r14, %rax, 8), %rax
	movsd	(%rax), %xmm2
	# abs
	comisd	%xmm2, %xmm2
	jnl	.Lnoabs2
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
	jmp	.Ldoupdate

.Lhaspivot:
	# Swap rows k and p
	movl	$0, %ecx
	movl	%r15d, %edx

.Lswap:
	cmpl	%edx, %ecx
	jge	.Lswapskip
	# j = %ecx
	# Compute address for A[k][j]
	movq	%r15, %rax
	imulq	%rbx, %rax
	addq	%rcx, %rax
	lea	(%r14, %rax, 8), %rax
	# Save this address
	movq	%rax, %r11
	# Compute address for A[p][j]
	movq	%r15, %rax
	imulq	%rbp, %rax
	addq	%rcx, %rax
	lea	(%r14, %rax, 8), %rax
	# Swap
	movsd	(%r11), %xmm4
	movsd	(%rax), %xmm5
	movsd	%xmm4, (%rax)
	movsd	%xmm5, (%r11)
	incl	%ecx
	jmp	.Lswap
.Lswapskip:
	
	# Now compute factor = A[k][k] (after swap, this is the pivot)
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
	movq	%r15, %rax
	imulq	%rbx, %rax
	addq	%r11, %rax
	lea	(%r14, %rax, 8), %rax
	movsd	(%rax), %xmm5
	
	# Load A[i][j]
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
	
	# Return info in %eax
	movl	%r12d, %eax
	
	# Pop stack
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret
	.size	lu, .-lu
	.section	.note.GNU-stack,"",@progbits
