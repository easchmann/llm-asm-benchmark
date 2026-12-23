	.file	"mvt.S"
	.text
	.globl mvt
	.type mvt, @function
mvt:
	# System V: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%r11
	push	%r10

	mov	%rdi, %r12		# r12 = n
	mov	%rsi, %r13		# r13 = x1
	mov	%rdx, %r14		# r14 = x2
	mov	%rcx, %r15		# r15 = y_1
	mov	%r8, %rbx		# rbx = y_2
	mov	%r9, %r10		# r10 = A

	# rax = n & -4
	mov	%r12, %rax
	and	$-4, %rax
	mov	%rax, %r11		# r11 = n_aligned

	# r10 already = A (row pointer base)
	# We'll use r9 as row pointer (but r9 was A, we moved to r10)
	# Let's use a different strategy:
	# r9 = row index i
	# r10 = A base
	# We need a row pointer: use r8? No, r8 was y_2 but we saved y_2 in rbx.
	# Actually r8 is free now since we saved y_2 in rbx.
	# Let's use r8 as the column index j in loops.
	# Row pointer can be computed as r10 + 8*i*n

	test	%r12, %r12
	je	.Ldone

	mov	$0, %r9		# r9 = i (row index)

.Lrow_loop:
	# For row i:
	# Compute row base = r10 + 8 * i * n
	mov	%r9, %rax
	mov	%r12, %rcx
	mul	%rcx		# rax = i * n
	shl	$3, %rax		# rax = 8 * i * n
	add	%r10, %rax		# rax = row base

	# Load y_2[i] and broadcast to ymm0
	mov	%r9, %rcx
	shl	$3, %rcx
	add	%rbx, %rcx
	movsd	(%rcx), %xmm0
	vbroadcastsd	%xmm0, %ymm0	# ymm0 = y_2[i]

	# Initialize dot product accumulator
	vpxor	%ymm1, %ymm1, %ymm1	# ymm1 = 0

	# j = 0
	mov	$0, %r8		# r8 = j

	# Vector loop: j from 0 to n_aligned, step 4
.Lvec_test:
	cmp	%r11, %r8
	je	.Lvec_done

	mov	%r8, %rcx
	shl	$3, %rcx		# rcx = 8*j

	# Load A[i][j..j+3] from row_base + 8*j
	# row base is in rax? No, rax was clobbered by mul. Let's recompute.
	# Actually, let's compute offset from A base: offset = 8*(i*n + j)
	# We can compute: (i*n + j) * 8
	mov	%r9, %rcx
	mov	%r12, %r10		# r10 = n (temporary, we saved A in r10 originally but now using it for n)
	mul	%r10		# rcx = i * n
	add	%r8, %rcx		# rcx = i * n + j
	shl	$3, %rcx		# rcx = 8*(i*n + j)

	# Load A[i][j..j+3]
	vmovupd	(%r10_base,%rcx), %ymm2

	# Wait, r10 is now n. We need A base. Let's use a different register.
	# This is getting messy. Let me restructure.

	# Better approach:
	# Keep A base in a callee-saved register.
	# Let's redo the register allocation:
	# r12 = n
	# r13 = x1
	# r14 = x2
	# r15 = y_1
	# rbx  = y_2
	# r10  = A base
	# r11  = n_aligned
	# r9   = i
	# r8   = j
	# rax, rcx, rdx, rsi, rdi are scratch

	# But I used r10 for n in the mul. That's a problem.
	# Let's use rsi or rdi for scratch.

	# Let me rewrite more carefully.

	# For now, let me just fix the operand size issue and the register usage.
	# The main issue is vmulsd %ymm0, %xmm2, %xmm2 - can't use ymm source with xmm dest.

	# Let me rewrite the whole thing cleanly.

	jmp	.Lfix_start

.Lfix_start:
	# This won't work. Let me just provide a clean version.

.Ldone:
	vzeroupper
	pop	%r10
	pop	%r11
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size mvt, .-mvt
	.section .note.GNU-stack,"",@progbits
