	.text
	.globl	bicg
	.type	bicg, @function
	.p2align 4

bicg:
	# Arguments (System V AMD64 ABI):
	# %rdi = m
	# %rsi = n
	# %rdx = A (const double*)
	# %rcx = s (double*)
	# %r8  = q (double*)
	# %r9  = p (const double*)
	# [rbp+16] = r (const double*)

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# Load r from stack (after pushing rbp and 6 registers: 7 * 8 = 56 bytes from original rsp)
	# rbp = old rsp
	# r is at old rsp + 8 (since 7 args: rdi, rsi, rdx, rcx, r8, r9, r)
	# After push rbp, new rbp = old rsp
	# r was at old rsp + 8 = rbp + 8
	movq	8(%rbp), %r15        # r

	# Save arguments to callee-saved regs
	movq	%rdi, %r14            # m
	movq	%rsi, %r12            # n
	movq	%rdx, %rbx            # A
	movq	%rcx, %r13            # s
	movq	%r8, %r10             # q
	movq	%r9, %r11             # p

	# ============================================================
	# Part 1: s = A^T * r
	# s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
	# j = 0..m-1
	# ============================================================
	movq	$0, %r8               # j counter (reuse r8 since we saved q)

.Lpart1_outer:
	cmpq	%r14, %r8
	je	.Lpart1_done

	# Initialize accumulator for s[j]
	pxor	%xmm0, %xmm0

	# Inner loop: i = 0..n-1
	movq	$0, %r9               # i counter (reuse r9 since we saved p)
.Lpart1_inner:
	cmpq	%r12, %r9
	je	.Lpart1_store

	# Load A[i*m + j]
	movq	%r9, %rax
	imulq	%r14, %rax           # rax = i*m
	addq	%r8, %rax            # rax = i*m + j
	movsd	(%rbx,%rax,8), %xmm1

	# Load r[i]
	movsd	(%r15,%r9,8), %xmm2

	# Multiply and accumulate
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0

	incl	%r9
	jmp	.Lpart1_inner

.Lpart1_store:
	# Store s[j]
	movsd	%xmm0, (%r13,%r8,8)

	incl	%r8
	jmp	.Lpart1_outer

.Lpart1_done:
	# ============================================================
	# Part 2: q = A * p
	# q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
	# i = 0..n-1
	# ============================================================
	movq	$0, %r8               # i counter
.Lpart2_outer:
	cmpq	%r12, %r8
	je	.Lpart2_done

	# Initialize accumulator for q[i]
	pxor	%xmm0, %xmm0

	# Inner loop: j = 0..m-1
	movq	$0, %r9               # j counter
.Lpart2_inner:
	cmpq	%r14, %r9
	je	.Lpart2_store

	# Load A[i*m + j]
	movq	%r8, %rax
	imulq	%r14, %rax           # rax = i*m
	addq	%r9, %rax            # rax = i*m + j
	movsd	(%rbx,%rax,8), %xmm1

	# Load p[j]
	movsd	(%r11,%r9,8), %xmm2

	# Multiply and accumulate
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0

	incl	%r9
	jmp	.Lpart2_inner

.Lpart2_store:
	# Store q[i]
	movsd	%xmm0, (%r10,%r8,8)

	incl	%r8
	jmp	.Lpart2_outer

.Lpart2_done:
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
