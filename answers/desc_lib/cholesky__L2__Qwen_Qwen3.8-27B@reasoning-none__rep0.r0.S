	.text
	.globl cholesky
	.type cholesky, @function

cholesky:
	# System V calling convention:
	#   %rdi = n
	#   %rsi = A (double*)
	
	# Save callee-saved registers we'll use
	pushq   %rbp
	pushq   %rbx
	pushq   %rcx
	pushq   %rdx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %rax
	
	# Set up frame pointer
	movq    %rsp, %rbp
	
	# %rdi = n, %rsi = A
	movq    %rdi, %r12      # n in r12
	movq    %rsi, %r13      # A pointer in r13
	
	# Load n as double for comparisons
	movq    %r12, %rax
	cqto    %rax, %rax      # no-op, just to be safe; actually we need n as double
	movq    %r12, %rax
	movq    %rax, %xmm1
	cvtsi2sdq %rax, %xmm1   # xmm1 = (double)n
	
	# We'll iterate k from 0 to n-1
	# For each k:
	#   1. Compute sum_{j=0}^{k-1} L[k][j] * L[j][j]  (which is the dot product of L[k][0..k-1] and L[0..k-1][0..k-1] diagonal... 
	#      Actually, we need: for the Cholesky decomposition,
	#      L[k][k] = sqrt(A[k][k] - sum_{j=0}^{k-1} L[k][j]^2)
	#      And for j < k: L[k][j] = (A[k][j] - sum_{m=0}^{j-1} L[k][m]*L[j][m]) / L[j][j]
	
	# Let me restructure the algorithm properly:
	# For k = 0 to n-1:
	#   For j = 0 to k:
	#     s = 0
	#     For m = 0 to j-1:
	#       s += L[k][m] * L[j][m]
	#     If j == k:
	#       s = A[k][k] - s   (note: when j==k, the sum is sum_{m=0}^{k-1} L[k][m]*L[k][m] = sum L[k][m]^2)
	#       if s < 0 (or very close to 0 / negative), return k+1
	#       L[k][k] = sqrt(s)
	#     Else:
	#       s = (A[k][j] - s) / L[j][j]
	#       L[k][j] = s
	#   Return 0
	
	# We need to handle this carefully. Let's use loops.
	
	# Main loop: k from 0 to n-1
	# We'll use integer counters.
	
	movq    $0, %r14         # k = 0
	
main_loop:
	# Check if k >= n
	movq    %r14, %rax
	cmpq    %r12, %rax
	jge     done_ok           # if k >= n, we're done
	
	# For this k, process j from 0 to k
	movq    $0, %r15         # j = 0
	
j_loop:
	# Check if j > k
	movq    %r15, %rax
	cmpq    %r14, %rax
	jg      next_k            # if j > k, move to next k
	
	# Compute s = sum_{m=0}^{j-1} L[k][m] * L[j][m]
	# If j == 0, s = 0 (no terms)
	
	# Initialize s = 0.0
	movsd   $0.0, %xmm2       # Actually, let's use a different approach
	# We'll accumulate in xmm2
	pxor    %xmm2, %xmm2      # s = 0.0
	
	# m from 0 to j-1
	movq    $0, %rcx          # m = 0
	
m_loop:
	# Check if m >= j
	cmpq    %r15, %rcx
	jge     m_done
	
	# Load L[k][m] = A[k*n + m]
	# L[j][m] = A[j*n + m]
	# Note: these are already computed (lower triangular part)
	
	# Address: A[k*n + m]
	movq    %r14, %rax        # k
	imulq   %r12, %rax        # k*n
	addq    %rcx, %rax        # + m
	movq    %rax, %r11        # save index
	leaq    (%r13, %r11, 8), %rax   # &A[k*n+m]
	movsd   (%rax), %xmm3     # L[k][m]
	
	# Address: A[j*n + m]
	movq    %r15, %rax        # j
	imulq   %r12, %rax        # j*n
	addq    %rcx, %rax        # + m
	leaq    (%r13, %rax, 8), %rax   # &A[j*n+m]
	movsd   (%rax), %xmm4     # L[j][m]
	
	# s += L[k][m] * L[j][m]
	mulsd   %xmm4, %xmm3
	addsd   %xmm3, %xmm2
	
	incq    %rcx
	jmp     m_loop
	
m_done:
	# Now xmm2 = s = sum_{m=0}^{j-1} L[k][m] * L[j][m]
	
	# Check if j == k
	cmpq    %r14, %r15
	jne     j_lt_k
	
	# j == k case:
	# Load A[k][k]
	movq    %r14, %rax
	imulq   %r12, %rax
	addq    %r14, %rax        # k*n + k
	leaq    (%r13, %rax, 8), %rax
	movsd   (%rax), %xmm3     # A[k][k]
	
	# s = A[k][k] - s
	subsd   %xmm2, %xmm3      # xmm3 = A[k][k] - sum L[k][m]^2
	
	# Check if s < 0 (with some tolerance? The problem says if not positive definite)
	# We need to check if xmm3 < 0
	# Use ucomisd
	ucomisd %xmm2, %xmm3     # compare xmm3 with 0.0 (xmm2 is 0)
	jb      fail_at_k         # if xmm3 < 0, fail
	# Also check for NaN? If A is symmetric positive definite, no NaNs. 
	# But if it's not positive definite, we might get negative or zero.
	# The problem says "not positive definite" - for Cholesky, we need strictly positive diagonal.
	# So if s <= 0, it's not positive definite. Let me check: positive definite means all leading principal minors > 0.
	# For Cholesky, we need A[k][k] - sum > 0. If it's exactly 0, it's semi-definite, not positive definite.
	# So we should fail if s <= 0.
	# ucomisd sets flags: 
	#   if xmm3 < 0: CF=1, ZF=0
	#   if xmm3 == 0: CF=0, ZF=1
	#   if xmm3 > 0: CF=0, ZF=0
	# So we fail if CF=1 OR ZF=1, i.e., s <= 0
	
	ucomisd %xmm2, %xmm3
	jbe     fail_at_k         # if s <= 0, fail
	
	# L[k][k] = sqrt(s)
	sqrtsd  %xmm3, %xmm3
	
	# Store L[k][k]
	movq    %r14, %rax
	imulq   %r12, %rax
	addq    %r14, %rax
	leaq    (%r13, %rax, 8), %rax
	movsd   %xmm3, (%rax)
	
	# Move to next j
	incq    %r15
	jmp     j_loop
	
j_lt_k:
	# j < k case:
	# Load A[k][j]
	movq    %r14, %rax
	imulq   %r12, %rax
	addq    %r15, %rax        # k*n + j
	leaq    (%r13, %rax, 8), %rax
	movsd   (%rax), %xmm3     # A[k][j]
	
	# s = A[k][j] - s
	subsd   %xmm2, %xmm3      # xmm3 = A[k][j] - sum L[k][m]*L[j][m]
	
	# Load L[j][j]
	movq    %r15, %rax
	imulq   %r12, %rax
	addq    %r15, %rax        # j*n + j
	leaq    (%r13, %rax, 8), %rax
	movsd   (%rax), %xmm4     # L[j][j]
	
	# L[k][j] = s / L[j][j]
	divsd   %xmm4, %xmm3
	
	# Store L[k][j]
	movq    %r14, %rax
	imulq   %r12, %rax
	addq    %r15, %rax        # k*n + j
	leaq    (%r13, %rax, 8), %rax
	movsd   %xmm3, (%rax)
	
	# Move to next j
	incq    %r15
	jmp     j_loop
	
next_k:
	# Increment k
	incq    %r14
	jmp     main_loop
	
fail_at_k:
	# Return k + 1
	movq    %r14, %rax
	addq    $1, %rax
	# Restore registers and return
	jmp     cleanup_return

done_ok:
	# Return 0
	xorl    %eax, %eax
	jmp     cleanup_return

cleanup_return:
	# Restore registers
	popl    %rax
	popl    %r15
	popl    %r14
	popl    %r13
	popl    %r12
	popl    %rdx
	popl    %rcx
	popl    %rbx
	popl    %rbp
	ret

	.section .rodata
.LC0:
	.quad 0.0
