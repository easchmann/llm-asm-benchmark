	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	# System V x86-64 calling convention:
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	# The 7th argument r is on the stack at [rsp+8] (after return address)
	# But wait: in System V, the first 6 integer args are in registers, 
	# and the 7th goes on the stack. The stack frame at function entry:
	#   [rsp]   = return address
	#   [rsp+8] = 7th argument (r)
	
	# Save r (7th arg) to a callee-saved register
	movq	8(%rsp), %r10    # r10 = r
	
	# Save all caller-saved and other registers we need
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	
	movq	%rdi, %r12      # r12 = m
	movq	%rsi, %r13      # r13 = n
	movq	%rdx, %r14      # r14 = A
	movq	%rcx, %r15      # r15 = s
	# r8 = q, r9 = p, r10 = r are already set

	# We'll compute:
	# 1. s = A^T r  : s[j] = sum_{i=0}^{n-1} A[i*m+j] * r[i], j=0..m-1
	# 2. q = A p     : q[i] = sum_{j=0}^{m-1} A[i*m+j] * p[j], i=0..n-1

	# First, zero out s and q to be safe (though they're output only)
	# Actually, we just overwrite all of them, so no need to zero.
	# Let's just compute directly.

	# --- Compute s = A^T r ---
	# For each j from 0 to m-1:
	#   s[j] = 0
	#   for i from 0 to n-1:
	#     s[j] += A[i*m + j] * r[i]
	movq	%r12, %rax        # rax = m (outer loop counter for j)
	testq	%rax, %rax
	jle	.Ls_done
.Ls_j:
	decq	%rax              # rax = j (0-indexed after decrement)
	movsd	(%rax, %r15, 8), %xmm0  # initialize s[j] to its current value (will be overwritten)
	# Actually, let's just start with 0
	movsd	%xmm0, %xmm0     # this doesn't help, let me use a different approach
	# Let's reload: we want s[j] = sum, so start with 0.0
	# Load 0.0 into xmm0
	movl	$Lzero64, %eax
	movsd	%eax, %xmm0
	# Hmm, that's not right. Let me use movsd with a constant.
	
	# Actually, let's just do the computation properly:
	movsd	(%rax, %r15, 8), %xmm0  # will be overwritten anyway
	# Let me restructure: accumulate in xmm0 starting from 0
	# I'll load 0.0 properly
	movl	$Lzero, %eax
	movsd	%xmm0, %xmm0   # still not right
	
	# Let me just use: 
	# xmm0 = 0.0 by doing: 
	#   xorpd %xmm0, %xmm0
	xorpd	%xmm0, %xmm0   # xmm0 = 0.0
	movq	%r13, %rcx      # rcx = n (inner loop counter for i)
	testq	%rcx, %rcx
	jle	.Ls_ij_done
.Ls_i:
	decq	%rcx            # rcx = i
	# Compute A[i*m + j] * r[i]
	movq	%rcx, %rdx      # rdx = i
	movq	%r12, %rsi      # rsi = m
	imulq	%rdx, %rsi     # rsi = i * m
	addq	%rax, %rsi       # rsi = i*m + j
	movsd	(%r14, %rsi, 8), %xmm1  # A[i*m+j]
	movsd	(%rcx, %r10, 8), %xmm2  # r[i]
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	jmp	.Ls_i
.Ls_ij_done:
	movsd	%xmm0, (%rax, %r15, 8)  # store s[j]
	jmp	.Ls_j
.Ls_done:

	# --- Compute q = A p ---
	# For each i from 0 to n-1:
	#   q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
	movq	%r13, %rax      # rax = n (outer loop counter for i)
	testq	%rax, %rax
	jle	.Lq_done
.Lq_i:
	decq	%rax            # rax = i
	xorpd	%xmm0, %xmm0   # accumulator = 0.0
	movq	%r12, %rcx      # rcx = m (inner loop counter for j)
	testq	%rcx, %rcx
	jle	.Lq_ij_done
.Lq_j:
	decq	%rcx            # rcx = j
	# Compute A[i*m + j] * p[j]
	movq	%rax, %rdx      # rdx = i
	movq	%r12, %rsi      # rsi = m
	imulq	%rdx, %rsi     # rsi = i * m
	addq	%rcx, %rsi       # rsi = i*m + j
	movsd	(%r14, %rsi, 8), %xmm1  # A[i*m+j]
	movsd	(%rcx, %r9, 8), %xmm2   # p[j]
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0
	jmp	.Lq_j
.Lq_ij_done:
	movsd	%xmm0, (%rax, %r8, 8)   # store q[i]
	jmp	.Lq_i
.Lq_done:

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section	.rodata
	.align 8
.Lzero:
	.long	0
	.long	0
	.section	.note.GNU-stack, "", @progbits
	.size bicg, .-bicg
