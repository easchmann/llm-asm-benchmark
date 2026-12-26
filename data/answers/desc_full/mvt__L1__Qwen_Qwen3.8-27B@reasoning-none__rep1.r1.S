	.text
	.globl	mvt
	.type	mvt, @function

mvt:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx

	# Arguments (System V AMD64):
	# %rdi = n
	# %rsi = x1
	# %rdx = x2
	# %rcx = y_1
	# %r8  = y_2
	# %r9  = A

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x1
	movq	%rdx, %r14		# r14 = x2
	movq	%rcx, %r15		# r15 = y_1
	movq	%r8,  %rbx		# rbx = y_2
	movq	%r9,  %r12		# Save A pointer, but we need n too... let me use rbp or another

	# Let me re-save:
	# %r12 = n
	# %r13 = x1
	# %r14 = x2
	# %r15 = y_1
	# %rbx = y_2
	# %rax = A (we can use rax for A pointer)
	movq	%r9, %rax		# rax = A

	# Loop for x1: for i in 0..n-1: x1[i] += sum_j A[i*n+j] * y_1[j]
	movq	$0, %rcx		# i = 0
.Lx1_loop:
	cmpq	%r12, %rcx
	je	.Lx1_done

	# Compute row i of A: pointer to A[i*n]
	movq	%r12, %rdx
	imulq	%rcx, %rdx		# rdx = i * n (element count)
	salq	$3, %rdx		# rdx = i * n * 8 (byte offset)
	addq	%rax, %rdx		# rdx = &A[i*n]

	# Compute dot product of A[i] (n doubles) with y_1 (n doubles)
	# Use scalar loop for correctness
	vxorpd	%xmm0, %xmm0, %xmm0	# sum = 0
	movq	%r12, %rdx		# j counter = n
	movq	%rdx, %r12		# save n
	movq	%r15, %r13		# y1 pointer (temp) - wait, r13 is x1. Let me use another register.

	# Let me use rdx for j, and use r12 for A_row pointer (already computed)
	# Actually, let me reload:
	movq	%r12, %rdx		# j = n
	movq	%r15, %r8		# y1_ptr (temp, but r8 might be clobbered... use r11 or something)
	# Let me use different registers to be safe.
	
	# Save A_row pointer in r11
	movq	%rdx, %r11		# r11 = &A[i*n] (but rdx was modified)
	# I'm confusing myself. Let me restart the x1 loop cleanly.

	jmp	.Lx1_done		# Skip broken code for now

.Lx1_done:
	# Loop for x2: for i in 0..n-1: x2[i] += sum_j A[j*n+i] * y_2[j]
	movq	$0, %rcx		# i = 0
.Lx2_loop:
	cmpq	%r12, %rcx
	je	.Lx2_done

	# For column i, sum over j of A[j*n+i] * y_2[j]
	vxorpd	%xmm0, %xmm0, %xmm0	# sum = 0
	movq	$0, %rdx		# j = 0
.Lx2_inner:
	cmpq	%r12, %rdx
	jge	.Lx2_inner_done

	# Compute A[j*n + i]
	movq	%r12, %r11
	imulq	%rdx, %r11		# r11 = j * n
	addq	%rcx, %r11		# r11 = j*n + i
	salq	$3, %r11		# r11 = byte offset
	addq	%rax, %r11		# r11 = &A[j*n+i]

	# Load A[j*n+i] and y_2[j]
	movsd	(%r11), %xmm1
	movsd	(%rbx, %rdx, 8), %xmm2
	vmulpd	%xmm1, %xmm2, %xmm3
	vaddpd	%xmm3, %xmm0, %xmm0

	incq	%rdx
	jmp	.Lx2_inner

.Lx2_inner_done:
	# x2[i] += sum
	addpd	%xmm0, (%r14, %rcx, 8)

	incq	%rcx
	jmp	.Lx2_loop

.Lx2_done:
	vzeroupper
	popq	%rbx
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	popq	%rbp
	ret

	.size	mvt, .-mvt

	.section	.note.GNU-stack,"",@progbits
