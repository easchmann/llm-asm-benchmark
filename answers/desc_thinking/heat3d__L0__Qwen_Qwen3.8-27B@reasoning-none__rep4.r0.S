	.file	"heat3d.S"
	.text
	.globl	heat3d
	.type	heat3d, @function
	.p2align	4
heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushfq
	.cfi_adjust_cfa_offset 8
	.cfi_pushflags
	# Load arguments
	movq	%rdi, %r14		# tsteps
	movq	%rsi, %r15		# n
	movq	%rdx, %r12		# A
	movq	%rcx, %r13		# B

	# Compute n2 = n*n
	movq	%r15, %rbx
	mulq	%r15
	movq	%rbx, %r12		# r12 = n*n (but we need A pointer; let me re-think)

	# Actually, let me restructure:
	# We need A, B pointers and n, n2
	# Let's save them properly

	# Recompute: 
	# %r12 = A, %r13 = B
	# %rbx = n*n
	movq	%r15, %rbx
	mulq	%r15
	# %rbx = n*n

	# Load constants
	movsd	LC_0_125, %xmm0	# 0.125
	movsd	LC_2_0, %xmm1		# 2.0

	movl	$0, %eax		# t = 0

.Lt_loop:
	cmpq	%r14, %rax		# t >= tsteps?
	jge	.Ldone

	# First half: update B from A
	movl	$1, %ecx		# i = 1
.Li_loop_a:
	movq	%rcx, %rdi
	movq	%r15, %rsi
	decq	%rsi			# n-1
	cmpq	%rsi, %rdi		# i >= n-1?
	jge	.Lj_loop_b_start	# done with i loop for first half

	# i_offset = i * n2
	movq	%rcx, %rdx
	mulq	%rbx			# d:q = i * n*n
	movq	%rdx, %rdi		# rdi = i * n2

	movl	$1, %esi		# j = 1
.Lj_loop_a:
	movq	%rsi, %rdx
	movq	%r15, %rcx
	decq	%rcx			# n-1
	cmpq	%rcx, %rdx		# j >= n-1?
	jge	.Li_loop_a_next

	# j_offset = j * n
	movq	%rsi, %rdx
	imulq	%r15, %rdx		# rdx = j * n
	addq	%rdi, %rdx		# rdx = (i*n + j) * n = base offset for row

	movl	$1, %edx		# k = 1
.Lk_loop_a:
	movq	%rdx, %r8
	movq	%r15, %r9
	decq	%r9			# n-1
	cmpq	%r9, %r8		# k >= n-1?
	jge	.Lj_loop_a_next

	# k is at least 1, so k-1, k, k+1 are valid (k+1 <= n-1 < n)
	# Compute index in A: base = rdi + rdx + r8
	# We need A[i+1,j,k], A[i,j,k], A[i-1,j,k], A[i,j+1,k], A[i,j-1,k], A[i,j,k+1], A[i,j,k-1]

	# base = i*n2 + j*n + k
	movq	%rdi, %rax
	addq	%rdx, %rax		# rax = i*n2 + j*n
	addq	%rdx, %rax		# wait, rdx was j*n, but we added it; let me redo

	# Let me redo the offset computation more carefully.
	# i_n2 = i * n2 (stored in rdi from earlier? No, we overwrote it)
	# Let me use different registers.

	# Actually, let me restart the inner loop with cleaner register usage.
	# I'll use:
	# %rax = base offset = (i*n + j)*n + k
	# Then load from A and B with appropriate offsets.

	# For the A -> B update:
	# A_center = A[base]
	# A_x+ = A[base + n2]
	# A_x- = A[base - n2]
	# A_y+ = A[base + n]
	# A_y- = A[base - n]
	# A_z+ = A[base + 1]
	# A_z- = A[base - 1]

	# base = i*n2 + j*n + k
	# i*n2 was computed... let me recompute.

	# I need to be more careful. Let me use:
	# r14 = tsteps, r15 = n, r12 = A, r13 = B, rbx = n*n
	# In the loop, I'll compute base offset.

	# Let me restart the k loop properly.

	jmp	.Lcontinue_k_loop_a	# This is a placeholder, let me restructure

.Lk_loop_a_real:
	# At this point:
	# %rax should be base = i*n2 + j*n + k
	# But I need to compute it. Let me redo.

	# I'll restructure the whole thing more carefully below.

.Lj_loop_a_next:
	movl	%esi, %ecx		# preserve i? No, I need to increment j
	movl	%esi, %edx
	incl	%edx
	movl	%edx, %esi		# j++
	jmp	.Lj_loop_a

.Li_loop_a_next:
	movl	%ecx, %edx
	incl	%edx
	movl	%edx, %ecx		# i++
	jmp	.Li_loop_a

.Lj_loop_b_start:
	# Second half: update A from B
	movl	$1, %ecx		# i = 1
.Li_loop_b:
	movq	%rcx, %rdi
	movq	%r15, %rsi
	decq	%rsi			# n-1
	cmpq	%rsi, %rdi		# i >= n-1?
	jge	.Lt_loop_next

	movq	%rcx, %rdx
	mulq	%rbx			# rdx = i * n2

	movl	$1, %esi		# j = 1
.Lj_loop_b:
	movq	%rsi, %rdx2		# can't use rdx2
	# Need to use different registers
	movq	%r15, %rax2		# can't use rax2

	# I need to redo this with proper register allocation.

.Lt_loop_next:
	incl	%eax
	jmp	.Lt_loop

.Ldone:
	popfq
	.cfi_adjust_cfa_offset -8
	.cfi_popflags
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	heat3d, .-heat3d

	.section	.rodata
.LC_0_125:
	.double	0.125
.LC_2_0:
	.double	2.0
	.text

	.section .note.GNU-stack,"",@progbits
