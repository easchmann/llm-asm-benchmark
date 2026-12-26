	.file	"bicg.S"
	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
	#
	# System V AMD64 calling convention:
	# %rdi = m
	# %rsi = n
	# %rdx = A (n x m row-major)
	# %rcx = s (output, m doubles)
	# %r8  = q (output, n doubles)
	# %r9  = p (const, m doubles)
	# 8(%rsp) = r (const, n doubles) - 7th argument on stack

	# Save callee-saved registers
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	movq	%rsp, %rbp

	# Save arguments to callee-saved or safe registers
	# r12 = m
	# r13 = n
	# r14 = A
	# r15 = s
	# rbx = q
	movq	%rdi, %r12      # m
	movq	%rsi, %r13      # n
	movq	%rdx, %r14      # A
	movq	%rcx, %r15      # s
	movq	%r8,  %rbx      # q

	# r11 = p (caller-saved, safe within function)
	movq	%r9, %r11       # p

	# r10 = r (from stack)
	# 7th argument was at original %rsp.
	# We pushed rbp, rbx, r12, r13, r14, r15, r10, r11 = 8 pushes
	# So original %rsp is at rbp + 64
	movq	64(%rbp), %r10  # r

	# ============================================================
	# Compute s = A^T * r
	# s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i], for j in [0, m)
	# ============================================================

	# Zero out s[0..m-1]
	movq	%r15, %rsi       # rsi = s
	movq	%r12, %rcx       # rcx = m (count of doubles)
	pxor	%xmm0, %xmm0
.Lzero_s:
	decq	%rcx
	jl	.Lzero_s_done
	movsd	%xmm0, (%rsi)
	addq	$8, %rsi
	jmp	.Lzero_s
.Lzero_s_done:

	# s[j] = sum_i A[i*m + j] * r[i]
	# Outer loop: j from 0 to m-1
	# Inner loop: i from 0 to n-1

	movq	$0, %rcx         # j = 0
	movq	%r15, %rsi       # rsi = &s[j]
	pxor	%xmm0, %xmm0     # xmm0 = 0.0

.Ls_outer:
	# s[j] starts at 0
	movsd	%xmm0, %xmm1    # xmm1 = 0.0

	# Inner loop over i
	movq	$0, %rdx         # i = 0

.Ls_inner:
	# Compute &A[i*m + j]
	movq	%rdx, %rax
	imulq	%r12, %rax      # rax = i * m
	addq	%rcx, %rax      # rax = i * m + j
	shlq	$3, %rax        # rax = (i*m + j) * 8
	addq	%r14, %rax      # rax = &A[i*m + j]

	# Load A[i*m + j]
	movsd	(%rax), %xmm2   # xmm2 = A[i*m + j]

	# Load r[i]
	movq	%rdx, %rax
	shlq	$3, %rax
	addq	%r10, %rax      # rax = &r[i]
	movsd	(%rax), %xmm3   # xmm3 = r[i]

	# Multiply and add
	mulsd	%xmm3, %xmm2    # xmm2 = A[i*m + j] * r[i]
	addsd	%xmm2, %xmm1    # xmm1 += product

	# Next i
	incq	%rdx
	cmpq	%r13, %rdx
	jl	.Ls_inner

	# Store s[j]
	movsd	%xmm1, (%rsi)

	# Next j
	addq	$8, %rsi
	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Ls_outer

	# ============================================================
	# Compute q = A * p
	# q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j], for i in [0, n)
	# ============================================================

	movq	$0, %rcx         # i = 0
	movq	%rbx, %rsi       # rsi = &q[i]
	pxor	%xmm0, %xmm0     # xmm0 = 0.0

.Lq_outer:
	# q[i] starts at 0
	movsd	%xmm0, %xmm1    # xmm1 = 0.0

	# Inner loop over j
	movq	$0, %rdx         # j = 0

.Lq_inner:
	# Compute &A[i*m + j]
	movq	%rcx, %rax
	imulq	%r12, %rax      # rax = i * m
	addq	%rdx, %rax      # rax = i * m + j
	shlq	$3, %rax        # rax = (i*m + j) * 8
	addq	%r14, %rax      # rax = &A[i*m + j]

	# Load A[i*m + j]
	movsd	(%rax), %xmm2   # xmm2 = A[i*m + j]

	# Load p[j]
	movq	%rdx, %rax
	shlq	$3, %rax
	addq	%r11, %rax      # rax = &p[j]
	movsd	(%rax), %xmm3   # xmm3 = p[j]

	# Multiply and add
	mulsd	%xmm3, %xmm2    # xmm2 = A[i*m + j] * p[j]
	addsd	%xmm2, %xmm1    # xmm1 += product

	# Next j
	incq	%rdx
	cmpq	%r12, %rdx
	jl	.Lq_inner

	# Store q[i]
	movsd	%xmm1, (%rsi)

	# Next i
	addq	$8, %rsi
	incq	%rcx
	cmpq	%r13, %rcx
	jl	.Lq_outer

	# ============================================================
	# Epilogue
	# ============================================================

	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	bicg, .-bicg

	.section .note.GNU-stack,"",@progbits
