	.text
	.globl histogram
	.type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# SysV x86-64:
#   %rdi = n
#   %rsi = data
#   %rdx = nbins
#   %rcx = hist

histogram:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rbp, %rsp
	# Save callee-saved registers: rbp, rbx, r12, r13, r14, r15 already pushed
	# Actually, we need to save rbp properly. Let me redo the prologue.

	# Let me restart with proper prologue
	# We already pushed rbp, rbx, r12-r15
	# Set up rbp for frame pointer
	# Actually, the first push was rbp, so:
	# rsp points to saved rbp
	# We need rbp = old rsp before pushes? Let me redo.

	# Let me just use a simpler approach: save what we need without frame pointer complexity.

	# Arguments:
	# %rdi = n
	# %rsi = data
	# %rdx = nbins
	# %rcx = hist

	# Save callee-saved registers we'll use
	# We pushed: rbp, rbx, r12, r13, r14, r15
	# Now rsp = original_rsp - 48
	# Let's set up a proper stack frame

	# Actually let me redo the whole thing cleanly.

	# Clear the stack and redo
	# Pop everything we pushed
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp

	# Now do proper prologue
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Now:
	# %rdi = n
	# %rsi = data
	# %rdx = nbins
	# %rcx = hist
	# r12 = n
	# r13 = data
	# r14 = nbins
	# r15 = hist
	# rbx = loop counter / temp

	movq	%rdi, %r12	# r12 = n
	movq	%rsi, %r13	# r13 = data
	movq	%rdx, %r14	# r14 = nbins
	movq	%rcx, %r15	# r15 = hist

	# Step 1: Zero out hist array
	# hist has nbins (r14) 8-byte elements
	cmpq	$0, %r14
	je	.Ldone	# nbins == 0, nothing to do (though spec says at least 1)

	movq	$0, %rax	# value to store
	movq	%r14, %rcx	# counter
	xorq	%rdx, %rdx	# edx = 0 for stosq? No, stosq uses rax
	# Use rep stosq to zero hist
	# stosq stores rax to [rdi] and increments rdi by 8
	movq	%r15, %rdi	# destination = hist
	rep	stosq
	# Now rdi = hist + 8*nbins, rcx = 0

	# Step 2: Main loop over data
	cmpq	$0, %r12
	je	.Ldone

	movq	%r13, %r13	# data pointer (already in r13)
	movq	%r12, %rcx	# rcx = n (loop count)

.Lloop:
	movq	(%r13), %rax	# rax = data[i]
	addq	$8, %r13		# data += 8
	leaq	(%r15, %rax, 8), %rdi	# rdi = hist + 8*data[i]
	lock	addq	$1, (%rdi)	# hist[data[i]]++
	loop	.Lloop
	jne	.Lloop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size histogram, .-histogram
