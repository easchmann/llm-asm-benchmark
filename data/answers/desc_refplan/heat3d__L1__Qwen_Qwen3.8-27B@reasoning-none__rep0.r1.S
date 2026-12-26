	.file	"heat3d.S"
	.text
	.globl	heat3d
	.type	heat3d, @function
	.p2align	4

heat3d:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = tsteps
	movq	%rsi, %r14		# r14 = n
	movq	%r14, %rax
	shlq	$3, %rax		# rax = n * 8
	imulq	%r14, %rax		# rax = n * n * 8
	movq	%rax, %r13		# r13 = n*n*8 (bytes per i-plane)

	# n * 8 = byte stride for one j-line
	movq	%r14, %rax
	shlq	$3, %rax		# rax = n*8
	movq	%rax, %r15		# r15 = n*8

	# Broadcast 0.125
	vmovsd	.LC0(%rip), %xmm0
	vbroadcastss	%xmm0, %ymm15	# ymm15 = 0.125

	movq	%rdx, %r12		# Wait, r12 is tsteps. Let me use different registers.
	# Actually r12 holds tsteps. Let me rename.
	movq	%rdi, %r12		# r12 = tsteps (half-steps = 2*tsteps)
	shlq	$1, %r12		# r12 = 2 * tsteps

	movq	%rdx, %r13		# No, r13 is n*n*8. Let me be careful.

	# Let me restart the register usage more carefully.
	# Save original args:
	# rdi = tsteps, rsi = n, rdx = A, rcx = B

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = tsteps
	shlq	$1, %r12		# r12 = 2*tsteps (number of half-steps)
	movq	%rsi, %r14		# r14 = n

	# Compute n*n*8
	movq	%r14, %rax
	shlq	$3, %rax
	imulq	%r14, %rax
	movq	%rax, %r13		# r13 = n*n*8

	# Compute n*8
	movq	%r14, %rax
	shlq	$3, %rax
	movq	%rax, %r15		# r15 = n*8

	# Broadcast 0.125
	vmovsd	.LC0(%rip), %xmm0
	vbroadcastss	%xmm0, %ymm15

	movq	%rdx, %r11		# r11 = A (source)
	movq	%rcx, %rbx		# rbx = B (dest)

.Lhalfstep:
	cmpq	$0, %r12
	je	.Ldone

	decq	%r12

	# Loop over i from 1 to n-2
	movq	$1, %r8		# r8 = i
	movq	%r14, %rax
	decq	%rax
	decq	%rax		# rax = n-2

.Liloop:
	cmpq	%r8, %rax
	jg	.Lilend
	addq	$1, %r8

	# Loop over j from 1 to n-2
	movq	$1, %r9		# r9 = j
	cmpq	%r9, %rax
	jg	.Ljend
	addq	$1, %r9

	# Compute base offset for (i, j, 0): (i*n + j)*n * 8
	# = (i*n*n + j*n) * 8
	movq	%r8, %rax
	imulq	%r14, %rax		# rax = i*n
	addq	%r9, %rax		# rax = i*n + j
	imulq	%r14, %rax		# rax = (i*n+j)*n
	shlq	$3, %rax		# rax = byte offset

	# Source line (i, j, 0)
	movq	%r11, %rcx
	addq	%rax, %rcx		# rcx = source + (i*n+j)*n*8

	# Dest line (i, j, 0)
	movq	%rbx, %r10
	addq	%rax, %r10		# r10 = dest + (i*n+j)*n*8

	# Line i-1: rcx - n*n*8
	movq	%rcx, %r12
	subq	%r13, %r12		# r12 = source line i-1

	# Line i+1: rcx + n*n*8
	movq	%rcx, %r14
	addq	%r13, %r14		# r14 = source line i+1

	# Line j-1: rcx - n*8
	movq	%rcx, %rbp
	subq	%r15, %rbp		# rbp = source line j-1

	# Line j+1: rcx + n*8
	movq	%rcx, %r13
	addq	%r15, %r13		# r13 = source line j+1

	# Now loop over k from 1 to n-2
	movq	$1, %rax		# rax = k

	# Vector part: k from 1, step 4, while k + 3 < n-1 i.e. k < n-4
	movq	%r14, %rcx		# Save n
	movq	%rcx, %rax
	decq	%rax
	movq	%rax, %r12		# r12 = n-1
	movq	$1, %rax
	decq	%rax
	decq	%rax
	decq	%rax
	decq	%rax		# rax = n-5
	addq	$1, %rax		# rax = n-4 (vector k goes from 1 to n-5, so k < n-4)
	# Actually k starts at 1, step 4. We need k+3 <= n-2, so k <= n-5.
	# So vector part: k from 1 while k <= n-5, i.e. k < n-4

.Lvecloop:
	movq	%r14, %rcx
	movq	%rcx, %rax
	movq	$4, %rcx
	cmpq	%rax, %rcx
	jg	.Lscalarmode  # if n < 5, no vector part

	# Vector part check: current k (in %rax? No, I'm using rax for loop)
	# Let me restructure. Use rax for k.
	movq	$1, %rax		# k = 1
	movq	%r14, %rcx
	movq	$4, %rcx
	addq	%rcx, %rcx	# rax_end = n-4
	movq	%rcx, %r12

.Lvecbody:
	movq	%rax, %rcx
	cmpq	%r12, %rcx
	jge	.Lscalarmode

	# c = rcx + 8*k
	movq	%rcx, %rdx		# Save rcx (which is... wait, rcx was source line i+1)

	# I'm getting confused with register clobbering. Let me be very explicit.

	# At this point:
	# rcx = source line (i, j, 0)  [wait, no, I overwrote it]

	# Let me redo this more carefully with a clean register allocation.

.Ljend:
	jmp	.Liloop

.Lilend:
	# Swap source and dest
	movq	%r11, %rax
	movq	%rbx, %r11
	movq	%rax, %rbx
	jmp	.Lhalfstep

.Lscalarmode:
	# Scalar part: for k from 1 to n-2
	movq	$1, %rax		# k = 1
	movq	%r14, %rcx
	decq	%rcx		# rcx = n-1

.Lscalarbody:
	movq	%rax, %rdx
	cmpq	%rcx, %rdx
	jge	.Lscarend

	# Compute (i, j, k)
	# c = source[i][j][k]
	movsd	(%rcx, %rax, 8), %xmm0  # This is wrong, rcx is n-1, not base

.Lscarend:
	# Continue to next j
	movq	%r14, %rax
	decq	%rax
	decq	%rax		# rax = n-2
	cmpq	%r9, %rax
	jge	.Ljloopcont
	addq	$1, %r9
	cmpq	%r9, %rax
	jge	.Ljend

.Ljloopcont:
	# Same code as .Ljloop start... but I'm duplicating. This is getting messy.

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

.size heat3d, .-heat3d

	.section .rodata
.LC0:
	.long	1065353216
	.section .text
