	.text
	.globl bicg
	.type bicg, @function

bicg:
	# void bicg(long m, long n, const double *A, double *s, double *q, const double *p, const double *r)
	# System V AMD64 ABI:
	# rdi = m
	# rsi = n
	# rdx = A
	# rcx = s
	# r8  = q
	# r9  = p
	# [rsp+8] = r
	#
	# We need to save: rbp, r12-r15, and the red zone / stack for 'r'

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12

	# Load 'r' from stack (it's at original rsp+8, but we've pushed 5 regs)
	# Original stack: [rsp] = return addr? No, caller pushed args on 6th arg.
	# System V: first 6 integer args in registers, rest on stack.
	# r = 7th arg, so it's at [rsp+8] at function entry.
	# After pushing 5 regs (rbp, r15, r14, r13, r12), rsp has moved by 5*8=40 bytes.
	# So r is at [rsp+40+8] = [rsp+48]
	movq	(%rsp, %rbp), %r11   # rbp = old rsp, so r is at [rbp+8]

	# Now we have:
	# %rdi = m
	# %rsi = n
	# %rdx = A
	# %rcx = s
	# %r8  = q
	# %r9  = p
	# %r11 = r

	# We'll use:
	# %r12 = m (keep for loops)
	# %r13 = n (keep for outer loop)
	# %r14 = A base
	# %r15 = s base

	movq	%rdi, %r12    # m
	movq	%rsi, %r13    # n
	movq	%rdx, %r14    # A
	movq	%rcx, %r15    # s

	# Zero out s: m doubles = m*8 bytes
	# s is in %r15, m is in %r12
	movq	%r12, %rax
	salq	$3, %rax       # rax = m * 8
	# Set zero register
	movapd	%xmm0, %xmm0
	# Use rep stosq or a loop to zero. Let's use a simple loop or memset-like.
	# Actually, we can use XORPS and store in a loop, or just use REP STOSB after converting to bytes.
	# m*8 bytes. Let's use a loop with stores.
	movq	%r15, %rdi    # dest
	movq	%rax, %rcx    # count in bytes... wait, stosq works in 8-byte chunks
	# Let's just do m iterations storing zero
	movq	%r12, %rcx
	jmp	*1f
	# Actually, let me just use a simple loop:
	1:
	testq	%rcx, %rcx
	jz	2f
	movq	%r15, %rdi
	movq	%r12, %rax
	# Let me restart the zeroing more cleanly

	# I'll redo this. Let me zero s with a loop.
	# Restore: r15=s, r12=m
	# Use rax as counter
	movq	%r12, %rax
	movapd	%xmm0, %xmm0
	zero_s_loop:
	testq	%rax, %rax
	jle	zero_s_done
	movsd	%xmm0, (%r15)
	addq	$8, %r15
	decq	%rax
	jmp	zero_s_loop
	zero_s_done:
	# But now r15 has been modified. Let me save the original s.

	# Let me redo more carefully.
	# Actually, the above approach is flawed because I'm modifying r15. Let me fix.

	# Let me restructure. I'll save s pointer and restore after zeroing.

	# Start over with the zeroing:
	# r15 = s (original), r12 = m
	# I already modified r15 above. Let me reload.
	movq	%rcx, %r15    # s again

	movq	%r12, %rax
	movapd	%xmm0, %xmm0
	zero_loop:
	testq	%rax, %rax
	jle	zero_done
	movsd	%xmm0, (%r15)
	addq	$8, %r15
	decq	%rax
	jmp	zero_loop
	zero_done:
	# Now s is zeroed, and r15 points to end of s.
	# We need original s again. Reload.
	movq	%rcx, %r15

	# Main loop: for each row i (0 to n-1)
	# i = 0
	movq	$0, %rax      # i

outer_loop:
	cmpq	%r13, %rax    # i < n?
	je	outer_done

	# A[i] starts at A + i*m
	# Compute row pointer: r14 + rax * r12 * 8
	movq	%rax, %rbx
	imulq	%r12, %rbx   # rbx = i * m
	salq	$3, %rbx       # rbx = i * m * 8
	leaq	(%r14, %rbx), %r10   # r10 = &A[i][0]

	# q[i] = sum over j of A[i][j] * p[j]
	# Initialize sum to 0
	movapd	%xmm1, %xmm1   # sum = 0
	movq	%r12, %rcx     # j = 0
	q_inner_loop:
	testq	%rcx, %rcx
	jge	q_inner_done
	# Load A[i][j]
	movsd	(%r10, %rcx, 8), %xmm2
	# Load p[j]
	movsd	(%r9, %rcx, 8), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1
	incq	%rcx
	jmp	q_inner_loop
	q_inner_done:
	# Store q[i]
	movsd	%xmm1, (%r8, %rax, 8)

	# Now: for each column j: s[j] += r[i] * A[i][j]
	# Load r[i]
	movsd	(%r11, %rax, 8), %xmm4   # xmm4 = r[i]

	movq	%r12, %rcx     # j = 0
	s_inner_loop:
	testq	%rcx, %rcx
	jge	s_inner_done
	# Load A[i][j]
	movsd	(%r10, %rcx, 8), %xmm2
	# Multiply by r[i]
	mulsd	%xmm4, %xmm2
	# Add to s[j]
	addsd	(%r15, %rcx, 8), %xmm2
	movsd	%xmm2, (%r15, %rcx, 8)
	incq	%rcx
	jmp	s_inner_loop
	s_inner_done:

	# Next row
	incq	%rax
	jmp	outer_loop
	outer_done:

	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size bicg, .-bicg
