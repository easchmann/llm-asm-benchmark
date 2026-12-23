	.section .text
	.globl bicg
	.type bicg, @function

bicg:
	# System V AMD64 calling convention:
	# %rdi = m
	# %rsi = n
	# %rdx = A (const double*, n x m row-major)
	# %rcx = s (double*, m elements, output)
	# %r8  = q (double*, n elements, output)
	# %r9  = p (const double*, m elements)
	# 7th arg: r (const double*, n elements) is at 8(%rsp)

	# Prologue: save callee-saved registers
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Load arguments into callee-saved registers
	movq	8(%rsp), %r15		# r15 = r (7th argument)
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %rbx		# rbx = s
	movq	%r8, %r13		# r13 = q  (overwrites n, save n elsewhere)
	
	# Wait, I overwrote n. Let me fix register allocation.
	# Let me redo the register allocation more carefully.

	# Actually, let me restart the register assignment:
	# r12 = m
	# r13 = n  
	# r14 = A
	# rbx = s
	# r15 = q
	# r11 = p
	# r10 = r (loaded from stack)

	# Let me just rewrite cleanly.
	# I'll use different registers.

	# Pop what I pushed, and redo properly
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp

	# Redo prologue properly
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# Load arguments
	movq	8(%rsp+8*8), %r10	# r10 = r (7th arg, now at 8(%rsp) + 8 bytes due to extra pushes)
	# Wait, after 7 pushes, the 7th arg is at 8(%rsp) + 8 = 16(%rsp)?
	# Original: 7th arg at 8(%rsp)
	# After 1 push: 7th arg at 16(%rsp)
	# After 2 pushes: 7th arg at 24(%rsp)
	# After k pushes: 7th arg at (8 + 8*k)(%rsp)
	# I pushed 8 registers: rbp, rbx, r12, r13, r14, r15, r10, r11
	# So 7th arg is at (8 + 8*8) = 72(%rsp)
	
	# This is getting messy. Let me use a cleaner approach.

	# Pop everything and start over
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp

	# Clean approach:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	subq	$8, %rsp		# align stack to 16 bytes (we have 8 pushes = 64 bytes, original stack was 16-aligned if caller did sub 8, but System V says stack must be 16-byte aligned on function entry. Actually, on entry, rsp is 8 mod 16. After 8 pushes (64 bytes), rsp is 0 mod 16. So we're aligned.)

	# Actually, let me just be careful. On entry, the 7th argument is at 8(%rsp).
	# I'll save the 7th argument before doing anything else.
	# But I already popped everything. Let me just write it correctly from scratch.

.Lstart:
	pushq	%rbp
	movq	%rsp, %rbp

	# Save callee-saved regs we will use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11

	# Load 7th argument (r) - it's at 8(%rbp) before any pushes by us? 
	# No: on entry, 7th arg is at 8(%rsp). After push %rbp, it's at 16(%rsp).
	# After 6 more pushes (rbx, r12-r15, r10, r11), it's at 16 + 48 = 64(%rsp).
	# Let's just load it from %rbp-relative: 8(%rbp) is where the 7th arg was when we saved rbp? 
	# Actually: on entry, rsp points to return address, 8(%rsp) = 7th arg.
	# After pushq %rbp: rsp = old_rsp - 8. 7th arg is at 16(%rsp) = 8(%rbp).
	# So 8(%rbp) is the 7th arg.
	movq	8(%rbp), %r10		# r10 = r

	# Now load other args into callee-saved regs
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %rbx		# rbx = s
	movq	%r8, %r15		# r15 = q
	movq	%r9, %r11		# r11 = p

	# Step 1: Zero out s[0..m-1]
	# Use movapd in a loop, but that's slow. Let's just do it.
	# Actually, let's use a simple loop with xorpd and movapd.
	movq	%r12, %rcx		# rcx = m (count of doubles to zero)
	movq	%rbx, %rdi		# rdi = pointer to s
	xorpd	%xmm0, %xmm0		# xmm0 = 0.0

.Lzero_loop:
	testq	%rcx, %rcx
	jle	.Lzero_done
	movapd	%xmm0, (%rdi)
	addq	$8, %rdi
	decq	%rcx
	jg	.Lzero_loop
.Lzero_done:

	# Step 2: Main loop over rows i = 0 to n-1
	movq	$0, %rax		# rax = i (row index)

.Lrow_loop:
	cmpq	%r13, %rax
	jge	.Ldone

	# Compute row pointer: &A[i][0] = A + i * m * 8
	movq	%rax, %rdx
	imulq	%r12, %rdx		# rdx = i * m
	leaq	(%r14, %rdx, 8), %rdx	# rdx = &A[i][0]

	# Load r[i]
	movsd	(%r10, %rax, 8), %xmm1	# xmm1 = r[i]
	movapd	%xmm1, %xmm3		# xmm3 = r[i] (keep a copy)

	# Initialize accumulator for q[i]
	pxor	%xmm2, %xmm2		# xmm2 = 0.0

	# Inner loop over columns j = 0 to m-1
	movq	$0, %rcx		# rcx = j

.Lcol_loop:
	# Load A[i][j] and p[j]
	movsd	(%rdx, %rcx, 8), %xmm4	# xmm4 = A[i][j]
	movsd	(%r11, %rcx, 8), %xmm5	# xmm5 = p[j]

	# q_sum += A[i][j] * p[j]
	mulsd	%xmm4, %xmm5		# xmm5 = A[i][j] * p[j]
	addsd	%xmm5, %xmm2		# xmm2 += A[i][j] * p[j]

	# s[j] += r[i] * A[i][j]
	mulsd	%xmm3, %xmm4		# xmm4 = r[i] * A[i][j]
	movsd	(%rbx, %rcx, 8), %xmm5	# xmm5 = s[j]
	addsd	%xmm4, %xmm5		# xmm5 = s[j] + r[i] * A[i][j]
	movsd	%xmm5, (%rbx, %rcx, 8)	# s[j] = xmm5

	# Next column
	incq	%rcx
	cmpq	%r12, %rcx
	jl	.Lcol_loop

	# Store q[i]
	movsd	%xmm2, (%r15, %rax, 8)	# q[i] = q_sum

	# Next row
	incq	%rax
	jmp	.Lrow_loop

.Ldone:
	# Epilogue: restore callee-saved registers
	leave
	ret

	.size bicg, .-bicg
	.section .note.GNU-stack, "", @progbits
