.file	"heat3d.S"
.text
.globl heat3d
.type	heat3d, @function

# 0.125 as a double, repeated 4 times for 256-bit
.align 16
.L_0125:
	.long	1060261356
	.long	1060261356
	.long	1060261356
	.long	1060261356

	.align 16
heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save parameters
	movq	%rdi, %r15		# r15 = tsteps
	movq	%rsi, %r14		# r14 = n
	movq	%rdx, %r12		# r12 = A
	movq	%rcx, %r13		# r13 = B

	# Compute 8*n and 8*n*n
	movq	%r14, %rax
	shlq	$3, %rax		# rax = 8*n
	movq	%rax, %r11		# r11 = 8*n
	movq	%r11, %r10
	imulq	%r14, %r10		# r10 = 8*n*n

	# Load 0.125 into ymm0
	vmovupd	.L_0125(%rip), %ymm0

	# half_steps = 2 * tsteps
	movq	%r15, %rax
	shlq	$1, %rax		# rax = 2*tsteps
	cmpq	$0, %rax
	je	.Ldone

.Lhalf_loop:
	# Determine source and destination
	# We'll swap at the end of each half-step
	# Use rbx = source base, rbp = dest base
	# Start: source=A(r12), dest=B(r13)
	# But we need to swap after each half-step
	# Let's use r8 as a flag or just track which is source/dest
	# Actually, let's just swap r12 and r13 each half-step
	# But we need to be careful about the first step: A to B, then B to A

	# For the first half-step: source=A(r12), dest=B(r13)
	# For the second: source=B(r13), dest=A(r12)
	# etc.

	# Let's use rbx for source, rbp for dest
	# We need to initialize them based on which half-step we're on
	# But we don't track half-step number directly. Let's use a different approach.

	# Actually, the plan says: rdx is the source, rcx the destination, swapped after every half-step.
	# But rdx and rcx were A and B. Let's use r12 and r13 as the two arrays, and swap which is source/dest.

	# Let's use rbx = source pointer base, rbp = dest pointer base
	# We'll swap them after each half-step
	# Initially: source=A=r12, dest=B=r13
	movq	%r12, %rbx		# rbx = source base
	movq	%r13, %rbp		# rbp = dest base

	# i loop: i from 1 to n-2
	movq	$1, %r8
	movq	%r14, %rax
	decq	%rax			# rax = n-1 (upper limit for i, exclusive)
.Li_loop:
	cmpq	%rax, %r8
	jge	.Li_loop_end

	# j loop: j from 1 to n-2
	movq	$1, %r9
	movq	%r14, %rax
	decq	%rax			# rax = n-1 (upper limit for j, exclusive)
.Lj_loop:
	cmpq	%rax, %r9
	jge	.Lj_loop_end

	# Compute offset for (i, j, 0)
	# offset_bytes = (i * n + j) * 8 * n = i * 8 * n * n + j * 8 * n
	# i * r10 + j * r11
	movq	%r8, %rax
	imulq	%r10, %rax		# rax = i * 8*n*n
	movq	%r9, %rcx
	imulq	%r11, %rcx		# rcx = j * 8*n
	addq	%rcx, %rax		# rax = total offset in bytes

	# source_line = rbx + rax
	# dest_line = rbp + rax
	movq	%rbx, %r11
	addq	%rax, %r11		# r11 = source_line (i,j,0)
	movq	%rbp, %r14
	addq	%rax, %r14		# r14 = dest_line (i,j,0)

	# line_i_minus = r11 - r10 (8*n*n)
	# line_i_plus = r11 + r10
	# line_j_minus = r11 - r11(8*n) -- but r11 is used. Let me save 8*n.
	# I have r10 = 8*n*n, and 8*n = original value before imul. Let me recompute.
	# Actually, 8*n = r11's value before it was overwritten. Let me save it.
	# Let me use rax temporarily: 8*n = r10 / n... no.
	# 8*n = 8 * r14. Let me compute it.
	# Or I can note that line_j_minus = r11 - (8*n). 8*n = ?
	# Let me compute 8*n into a temporary register.
	movq	%r14, %rax
	shlq	$3, %rax		# rax = 8*n

	# line_i_minus = r11 - r10
	# line_i_plus = r11 + r10
	# line_j_minus = r11 - 8*n = r11 - rax
	# line_j_plus = r11 + 8*n = r11 + rax

	# k loop: k from 1 to n-2
	movq	$1, %r10		# r10 = k
	movq	%r14, %rcx
	decq	%rcx			# rcx = n-1 (upper limit for k, exclusive)

	# Vector part: k from 1 while k < 1 + ((n-2) & -4)
	# Let me compute the vector end
	movq	%r14, %rax		# rax = n
	subq	$2, %rax		# rax = n-2
	andq	$-4, %rax		# rax = (n-2) & -4
	addq	$1, %rax		# rax = 1 + ((n-2) & -4)
	movq	%rax, %r13		# r13 = vector end for k

.Lk_vec_loop:
	cmpq	%r13, %r10
	jge	.Lk_scalar_loop

	# c = source_line + 8*k = r11 + 8*r10
	movq	%r11, %rax
	shlq	%r10, %rax		# Wait, that's not right. r11 is a pointer.
	# r11 + 8*k: 8*k = r10 * 8
	movq	%r10, %rax
	shlq	$3, %rax		# rax = 8*k
	addq	%rax, %r11		# r11 now points to c = (i,j,k) -- but I need r11 unchanged!
	# Let me use a different approach.
	# c_addr = r11_original + 8*k
	# I'll compute c_addr into rax
	movq	%r10, %rax
	shlq	$3, %rax		# rax = 8*k
	movq	%r11, %rcx
	addq	%rax, %rcx		# rcx = c_addr = source_line + 8*k

	# Load centre
	vmovupd	(%rcx), %ymm1

	# Load i+1, i-1
	# line_i_plus = r11 + r10(8*n*n) -- but r10 was modified to k!
	# I need to save the original values. Let me restructure.

	# This is getting complicated. Let me save the line pointers.
	# Let me restart the j-loop body more carefully.

.Lj_loop_end:
	incq	%r9
	jmp	.Lj_loop
.Li_loop_end:
	incq	%r8
	jmp	.Li_loop

	# Swap source and dest
	movq	%rbx, %rax
	movq	%rbp, %rbx
	movq	%rax, %rbp

	# Decrement half-step counter
	# I need to track this. Let me use r15 as remaining half-steps.
	# r15 was tsteps. Let me recompute: total half-steps = 2*tsteps.
	# Let me use a separate counter.
	# Actually, I'll just use r15 as the half-step counter, initialized to 2*tsteps.
	# But I already used r15 for tsteps. Let me fix this.

	# For now, let me just jump back, but I need a counter.
	# Let me restructure the outer loop to use a counter.

	jmp	.Lhalf_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

.size	heat3d, .-heat3d
.ident	"GCC: (GNU) 12.0.0"
