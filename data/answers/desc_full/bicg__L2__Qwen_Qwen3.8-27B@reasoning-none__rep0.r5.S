	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	# System V x86-64 calling convention:
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	# 7th argument r is on the stack at [rsp+8] (after return address)

	# Save r (7th arg) to a callee-saved register
	# We need to be careful: the return address is at [rsp], so 7th arg is at [rsp+8]
	movq	%r10, %r10     # dummy to avoid confusion
	movq	8(%rsp), %r10    # r10 = r

	# Save callee-saved registers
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

	# --- Compute s = A^T r ---
	# s[j] = sum_{i=0}^{n-1} A[i*m+j] * r[i], for j=0..m-1
	movq	%r12, %rax        # rax = m (outer loop counter for j)
	testq	%rax, %rax
	jle	.Ls_done
.Ls_j:
	decq	%rax              # rax = j (0-indexed after decrement)
	xorpd	%xmm0, %xmm0   # accumulator = 0.0
	movq	%r13, %rcx      # rcx = n (inner loop counter for i)
	testq	%rcx, %rcx
	jle	.Ls_ij_done
.Ls_i:
	decq	%rcx            # rcx = i
	# Compute A[i*m + j] * r[i]
	# We need to compute i*m + j
	# Use r11 as temp
	movq	%rcx, %r11      # r11 = i
	movq	%r12, %rsi      # rsi = m
	imulq	%r11, %rsi     # rsi = i * m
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
	# q[i] = sum_{j=0}^{m-1} A[i*m+j] * p[j], for i=0..n-1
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
	# We need to compute i*m + j
	movq	%rax, %r11      # r11 = i
	movq	%r12, %rsi      # rsi = m
	imulq	%r11, %rsi     # rsi = i * m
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

	.size	bicg, .-bicg
	.section	.note.GNU-stack, "", @progbits
