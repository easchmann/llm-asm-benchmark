	.text
	.globl atax
	.type atax, @function

atax:
	# Arguments (System V):
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = x
	# r8  = y
	# r9  = tmp

	# Save callee-saved registers
	pushq   %rbx
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# Assign registers
	movq    %rdi, %r12    # r12 = m
	movq    %rsi, %r13    # r13 = n
	movq    %rdx, %r14    # r14 = A
	movq    %rcx, %r15    # r15 = x
	movq    %r8,  %rbx    # rbx = y
	movq    %r9,  %rbp    # rbp = tmp

	# ========================================
	# Phase 1: tmp = A * x
	# tmp[i] = sum_j A[i*n + j] * x[j]
	# ========================================

	# i = 0
	movq    $0, %rdi      # rdi = i (outer loop counter)

p1_outer:
	# if i >= m, break
	cmpq    %r12, %rdi
	jge     p1_done

	# Initialize accumulator
	movsd   $0.0, %xmm1   # xmm1 = 0.0

	# j = 0
	movq    $0, %rsi      # rsi = j (inner loop counter)

p1_inner:
	# if j >= n, break
	cmpq    %r13, %rsi
	jge     p1_store_tmp

	# Compute address of A[i*n + j]
	# addr = r14 + 8 * (i * n + j)
	movq    %rdi, %rax    # rax = i
	imulq   %r13, %rax    # rax = i * n
	addq    %rsi, %rax    # rax = i * n + j
	leaq    (%r14, %rax, 8), %rax  # rax = address of A[i*n + j]

	# Load A[i*n + j]
	movsd   (%rax), %xmm0

	# Load x[j]
	movsd   (%r15, %rsi, 8), %xmm2

	# Multiply and accumulate
	mulsd   %xmm2, %xmm0
	addsd   %xmm0, %xmm1

	# j++
	incq    %rsi
	jmp     p1_inner

p1_store_tmp:
	# Store accumulator to tmp[i]
	movsd   %xmm1, (%rbp, %rdi, 8)

	# i++
	incq    %rdi
	jmp     p1_outer

p1_done:
	# ========================================
	# Phase 2: y = A^T * tmp
	# y[i] = sum_k A[k*n + i] * tmp[k]
	# ========================================

	# i = 0 (now i iterates over n, the columns)
	movq    $0, %rdi      # rdi = i (outer loop counter, 0 to n-1)

p2_outer:
	# if i >= n, break
	cmpq    %r13, %rdi
	jge     p2_done

	# Initialize accumulator
	movsd   $0.0, %xmm1   # xmm1 = 0.0

	# k = 0
	movq    $0, %rsi      # rsi = k (inner loop counter, 0 to m-1)

p2_inner:
	# if k >= m, break
	cmpq    %r12, %rsi
	jge     p2_store_y

	# Compute address of A[k*n + i]
	# addr = r14 + 8 * (k * n + i)
	movq    %rsi, %rax    # rax = k
	imulq   %r13, %rax    # rax = k * n
	addq    %rdi, %rax    # rax = k * n + i
	leaq    (%r14, %rax, 8), %rax  # rax = address of A[k*n + i]

	# Load A[k*n + i]
	movsd   (%rax), %xmm0

	# Load tmp[k]
	movsd   (%rbp, %rsi, 8), %xmm2

	# Multiply and accumulate
	mulsd   %xmm2, %xmm0
	addsd   %xmm0, %xmm1

	# k++
	incq    %rsi
	jmp     p2_inner

p2_store_y:
	# Store accumulator to y[i]
	movsd   %xmm1, (%rbx, %rdi, 8)

	# i++
	incq    %rdi
	jmp     p2_outer

p2_done:
	# Restore callee-saved registers
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	popq    %rbx

	ret
