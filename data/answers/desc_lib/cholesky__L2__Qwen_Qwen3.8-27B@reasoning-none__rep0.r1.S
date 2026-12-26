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
	pushq   %r11
	pushq   %rax
	
	# Set up frame pointer
	movq    %rsp, %rbp
	
	# %rdi = n, %rsi = A
	movq    %rdi, %r12      # n in r12
	movq    %rsi, %r13      # A pointer in r13
	
	# We'll iterate k from 0 to n-1
	movq    $0, %r14         # k = 0
	jmp     check_k

main_loop:
	# For this k, process j from 0 to k
	movq    $0, %r15         # j = 0

j_loop:
	# Check if j > k
	cmpq    %r14, %r15
	jg      next_k
	
	# Compute s = sum_{m=0}^{j-1} L[k][m] * L[j][m]
	# Initialize s = 0.0
	pxor    %xmm2, %xmm2      # s = 0.0
	
	# If j == 0, skip the m loop
	cmpq    $0, %r15
	jne     m_loop_start
	jmp     m_done

m_loop_start:
	movq    $0, %rcx          # m = 0

m_loop:
	# Check if m >= j
	cmpq    %r15, %rcx
	jge     m_done
	
	# Load L[k][m] = A[k*n + m]
	movq    %r14, %rax        # k
	imulq   %r12, %rax        # k*n
	addq    %rcx, %rax        # + m
	leaq    (%r13, %rax, 8), %rax   # &A[k*n+m]
	movsd   (%rax), %xmm3     # L[k][m]
	
	# Load L[j][m] = A[j*n + m]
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
	
	# Check if s <= 0
	# We'll compare with 0.0
	movapd  %xmm2, %xmm4      # xmm4 = 0.0
	ucomisd %xmm4, %xmm3
	jb      fail_at_k         # if xmm3 < 0, fail
	jz      fail_at_k         # if xmm3 == 0, fail (not positive definite)
	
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
	jmp     check_k

check_k:
	# Check if k >= n
	cmpq    %r12, %r14
	jge     done_ok
	jmp     main_loop

fail_at_k:
	# Return k + 1
	movq    %r14, %rax
	addq    $1, %rax
	jmp     cleanup_return

done_ok:
	# Return 0
	xorl    %eax, %eax
	jmp     cleanup_return

cleanup_return:
	# Restore registers
	popl    %rax
	popl    %r11
	popl    %r15
	popl    %r14
	popl    %r13
	popl    %r12
	popl    %rdx
	popl    %rcx
	popl    %rbx
	popl    %rbp
	ret

	.section .note.GNU-stack,"",@progbits
