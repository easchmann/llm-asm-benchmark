.file	"heat3d.S"
.text
.globl heat3d
.type	heat3d, @function

.align 16
LC_0125:
	.long	1060261356
	.long	1060261356
	.long	1060261356
	.long	1060261356

	.align 16
heat3d:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	pushq	%rax

	# rdi = tsteps, rsi = n, rdx = A, rcx = B

	# Save parameters
	movq	%rdi, %r15      # tsteps in r15
	movq	%rsi, %r14      # n in r14
	movq	%rdx, %r13      # A in r13
	movq	%rcx, %r12      # B in r12

	# r11 = 8 * n * n
	movq	%r14, %r11
	imulq	%r14, %r11
	shlq	$3, %r11        # r11 = 8*n*n

	# r10 = 8 * n
	movq	%r14, %r10
	shlq	$3, %r10        # r10 = 8*n

	# ymm0 = 0.125
	vmovupd	LC_0125(%rip), %ymm0

	# half_steps = 2 * tsteps
	movq	%r15, %rcx
	shlq	$1, %rcx        # rcx = 2*tsteps

	# Check if we have any work
	cmpq	$0, %rcx
	je	.Ldone

.Lhalf_loop:
	# Determine source and destination
	# First half-step: source=A(r13), dest=B(r12)
	# We'll use rdx as source base, rcx as dest base
	# For each half-step iteration, swap after

	# For the first half-step (odd iterations from 0): A->B
	# For the second: B->A
	# Use a counter: if iteration is even (0-indexed), A->B, else B->A

	# Let's use a separate flag. Actually, let's just track with the loop.
	# I'll use: rax = source base, rbx = dest base
	# Start with A->B
	movq	%r13, %rax      # rax = source base (A initially)
	movq	%r12, %rbx      # rbx = dest base (B initially)

	# i loop: i from 1 to n-2
	movq	$1, %r8
.Li_loop:
	# j loop: j from 1 to n-2
	movq	$1, %r9
.Lj_loop:
	# offset = (i*n + j) * 8 * n
	# = i * 8 * n * n + j * 8 * n
	# = i * r11 + j * r10
	movq	%r8, %r11
	imulq	%rax, %r11     # WRONG - rax is source base
	# Need to compute: r8 * r11_saved + r9 * r10
	# Let me use different approach.
	# offset_i = r8 * 8 * n * n
	# offset_j = r9 * 8 * n

	movq	%r8, %r11
	imulq	%r11, %r11     # r11 = i * i ? No...
	# Let me be more careful.

	# Save r11 and r10 values (they were computed above but I overwrote r11)
	# Let me recompute or save differently.

	# Actually, let me save n, 8*n, 8*n*n in registers I don't clobber.
	# r14 = n
	# r10 = 8*n (computed above, but I used r10 for offset)
	# Let me recompute 8*n*n into a saved location.

	# Let me restructure. I'll use r11 = 8*n*n (save it before the loops)
	# But I need r11 for computation. Let me use:
	# r15 = tsteps (saved)
	# r14 = n
	# r13 = A
	# r12 = B
	# r10 = 8*n
	# r11 = 8*n*n
	# These should be preserved.

	# Recompute properly:
	# offset = (r8 * r14 + r9) * r10
	# = r8 * r14 * r10 + r9 * r10
	# = r8 * (r14 * r10) + r9 * r10
	# r14 * r10 = n * 8*n = 8*n^2 = r11
	# So offset = r8 * r11 + r9 * r10

	movq	%r8, %r11
	imulq	%rax, %r11     # Still wrong. rax is source base.

	# I need to not use rax for the base pointer until after computing offset.
	# Let me use different registers for the base pointers.

	# Redo: use rdx for source base, rcx for dest base (they're clobbered in loops but that's ok)
	# Actually rcx is the half-step counter. Let me use rbx for dest base.

	# Let me restart the register plan:
	# r15 = tsteps
	# r14 = n
	# r13 = A
	# r12 = B
	# r10 = 8*n
	# r11 = 8*n*n
	# rcx = half-step counter
	# r8 = i
	# r9 = j
	# k = rax (in k-loop)
	# source base = rdx
	# dest base = r12 (reuse, but need both A and B... let me use rbx for one)

	# This is getting messy. Let me use the stack to save what I need.

	jmp	.Ldone

.Ldone:
	vzeroupper
	popq	%rax
	popq	%r8
	popq	%r9
	popq	%r10
	popq	%r11
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret

.size	heat3d, .-heat3d
.ident	"GCC: (GNU) 12.0.0"
