	.text
	.p2align 4
	.globl sort8
	.type sort8, @function

# void sort8(long n, long *a)
#   rdi = n (positive multiple of 8)
#   rsi = a (in/out, sorted in place in groups of 8)
#
# Register map (after prologue):
#   rdi = block counter (n/8)
#   rsi = p, base pointer of current 8-element block
#   rax=e0 rdx=e1 r8=e2 r9=e3 r10=e4 r11=e5 rbx=e6 r12=e7
#   rcx = scratch temporary for compare-exchanges
#
# Compare-exchange macro: afterwards %1 <= %2 (signed).
#   t = X; cmp Y,X (computes X-Y); if X>Y: X=Y; Y=t.
.macro CE x, y
	movq	\x, %rcx
	cmpq	\y, \x
	cmovgq	\y, \x
	cmovgq	%rcx, \y
.endm

sort8:
	pushq	%rbx
	pushq	%r12

	shrq	$3, %rdi		# gcnt = n / 8
	je	.Ldone			# (defensive; contract guarantees n >= 8)

.Lloop:
	# load the 8 elements of the current block
	movq	0(%rsi), %rax
	movq	8(%rsi), %rdx
	movq	16(%rsi), %r8
	movq	24(%rsi), %r9
	movq	32(%rsi), %r10
	movq	40(%rsi), %r11
	movq	48(%rsi), %rbx
	movq	56(%rsi), %r12

	# sorting network for 8 inputs: 19 CEs, 6 stages
	# Stage 1
	CE	%rax, %rdx			# (e0,e1)
	CE	%r8,  %r9			# (e2,e3)
	CE	%r10, %r11			# (e4,e5)
	CE	%rbx, %r12			# (e6,e7)
	# Stage 2
	CE	%rax, %r8			# (e0,e2)
	CE	%rdx, %r9			# (e1,e3)
	CE	%r10, %rbx			# (e4,e6)
	CE	%r11, %r12			# (e5,e7)
	# Stage 3
	CE	%rdx, %r8			# (e1,e2)
	CE	%r11, %rbx			# (e5,e6)
	# Stage 4
	CE	%rax, %r10			# (e0,e4)
	CE	%rdx, %r11			# (e1,e5)
	CE	%r8,  %rbx			# (e2,e6)
	CE	%r9,  %r12			# (e3,e7)
	# Stage 5
	CE	%r8,  %r10			# (e2,e4)
	CE	%r9,  %r11			# (e3,e5)
	# Stage 6
	CE	%rdx, %r8			# (e1,e2)
	CE	%r9,  %r10			# (e3,e4)
	CE	%r11, %rbx			# (e5,e6)

	# store the sorted block back in place
	movq	%rax, 0(%rsi)
	movq	%rdx, 8(%rsi)
	movq	%r8,  16(%rsi)
	movq	%r9,  24(%rsi)
	movq	%r10, 32(%rsi)
	movq	%r11, 40(%rsi)
	movq	%rbx, 48(%rsi)
	movq	%r12, 56(%rsi)

	addq	$64, %rsi		# p += 8 elements
	decq	%rdi
	jne	.Lloop

.Ldone:
	popq	%r12
	popq	%rbx
	ret
	.size sort8, .-sort8

	.section .note.GNU-stack,"",@progbits
