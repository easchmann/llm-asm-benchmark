	.text
	.globl	bicg
	.type	bicg, @function

bicg:
	# Arguments:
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

	# Load r from stack
	movq	16(%rbp), %r15    # r

	# Save arguments to callee-saved regs
	movq	%rdi, %r14        # m
	movq	%rsi, %r12        # n
	# %rdx = A (keep in rdx, but rdx is caller-saved; let's save it)
	# Actually rdx is volatile. Let's save A pointer.
	# We need: A, s, q, p, r, m, n
	# Available callee-saved: rbx, r12-r15, rbp
	# Let's use: r14=m, r12=n, r15=r, rbx=A, r13=s, r12... wait r12 is n.
	# Let me reassign:
	# r14 = m
	# r12 = n  
	# r15 = r
	# rbx = A
	# r13 = s
	# We need q and p too. 
	# We can reload q and p from... no, they're in volatile regs.
	# Let's save q and p too. But we only have limited callee-saved regs.
	# Callee-saved: rbx, r12, r13, r14, r15, rbp (and rsp)
	# We need: m, n, A, s, q, p, r = 7 values
	# rbp is stack pointer base. 
	# So: rbx=A, r12=n, r13=s, r14=m, r15=r
	# That's 5. We need q and p too. 
	# Hmm, we can put q and p on the stack or use other tricks.
	# Actually, we can store q and p in memory (on stack) since we don't need them in regs all the time.

	movq	%rdx, %rbx        # A
	movq	%rcx, %r13        # s
	# q is in r8, p is in r9. Let's save them to stack.
	subq	$16, %rsp
	movq	%r8, (%rsp)       # save q
	movq	%r9, 8(%rsp)      # save p

	# ============================================================
	# Part 1: s = A^T * r
	# s[j] = sum_{i=0}^{n-1} A[i*m + j] * r[i]
	# j = 0..m-1
	# ============================================================
	movq	$0, %r11          # j counter (r11 is volatile, fine)
.Lpart1_outer:
	cmpq	%r14, %r11
	je	.Lpart1_done

	# Initialize accumulator for s[j]
	movsd	$.LC_zero, %xmm0

	# Inner loop: i = 0..n-1
	movq	$0, %r10          # i counter
.Lpart1_inner:
	cmpq	%r12, %r10
	je	.Lpart1_store

	# Load A[i*m + j]
	movq	%r10, %rax
	imulq	%r14, %rax        # rax = i*m
	addq	%r11, %rax        # rax = i*m + j
	movsd	(%rbx,%rax,8), %xmm1

	# Load r[i]
	movsd	(%r15,%r10,8), %xmm2

	# Multiply and accumulate
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0

	incl	%r10
	jmp	.Lpart1_inner

.Lpart1_store:
	# Store s[j]
	movsd	%xmm0, (%r13,%r11,8)

	incl	%r11
	jmp	.Lpart1_outer

.Lpart1_done:
	# ============================================================
	# Part 2: q = A * p
	# q[i] = sum_{j=0}^{m-1} A[i*m + j] * p[j]
	# i = 0..n-1
	# ============================================================
	movq	(%rsp), %r10      # reload q pointer
	movq	8(%rsp), %r11     # reload p pointer

	movq	$0, %r13          # reuse r13 as i counter now (we saved s already, but s is in r13... wait)
	# Oops, r13 still holds s pointer. Let me use a different reg.
	# Actually we're done with s. Let me use r13 as i counter.
	# Wait, I need to be more careful. Let me use r10 for q, r11 for p, and a new counter.

	# Let me redo: use r10 = q ptr, r11 = p ptr
	# i counter can be in a volatile reg, say r8 (free now)
	movq	%r8, %r8          # r8 is free, use as i counter

	movq	$0, %r8
.Lpart2_outer:
	cmpq	%r12, %r8
	je	.Lpart2_done

	# Initialize accumulator for q[i]
	movsd	$.LC_zero, %xmm0

	# Inner loop: j = 0..m-1
	movq	$0, %r9           # j counter
.Lpart2_inner:
	cmpq	%r14, %r9
	je	.Lpart2_store

	# Load A[i*m + j]
	movq	%r8, %rax
	imulq	%r14, %rax        # rax = i*m
	addq	%r9, %rax         # rax = i*m + j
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
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.section .rodata
.LC_zero:
	.value	0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0x0, 0x0
	.text
