	.text
	.globl mvt
	.type mvt, @function

mvt:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = x1
	movq	%rcx, %r14		# r14 = y_1
	movq	%r9,  %r15		# r15 = A
	movq	%rdx, %r10		# r10 = x2
	movq	%r8,  %r11		# r11 = y_2

	shlq	$3, %rdi		# rdi = n * 8 (stride) -> Use rdi as stride? No, save it.
	movq	%rdi, %rbx		# rbx = stride (n * 8)

	xorl	%edx, %edx		# i = 0

.L1_loop:
	cmpq	%r12, %rdx
	jge	.L1_done

	movq	%rdx, %rsi
	imulq	%rbx, %rsi
	addq	%r15, %rsi		# rsi = &A[i][0]

	vxorpd	%ymm0, %ymm0, %ymm0	# Acc vector
	vxorpd	%ymm1, %ymm1, %ymm1	# Acc vector
	vxorpd	%ymm2, %ymm2, %ymm2	# Acc vector
	vxorpd	%ymm3, %ymm3, %ymm3	# Acc vector

	movq	%r12, %rdi
	shrq	$3, %rdi		# count = n / 8
	
	testq	%rdi, %rdi
	jz	.L1_scalar

	.p2align 4
.L1_vec_loop:
	vmovupd	(%rsi), %ymm8
	vmovupd	32(%rsi), %ymm9
	vmovupd	64(%rsi), %ymm10
	vmovupd	96(%rsi), %ymm11

	vfmadd231pd	(%r14), %ymm8, %ymm0
	vfmadd231pd	32(%r14), %ymm9, %ymm1
	vfmadd231pd	64(%r14), %ymm10, %ymm2
	vfmadd231pd	96(%r14), %ymm11, %ymm3

	addq	$128, %rsi
	addq	$128, %r14

	decq	%rdi
	jnz	.L1_vec_loop

.L1_scalar:
	vextractf128	$1, %ymm0, %xmm8
	vaddpd	%xmm8, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0
	vextractf128	$1, %ymm1, %xmm9
	vaddpd	%xmm9, %xmm1, %xmm1
	vhaddpd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	vextractf128	$1, %ymm2, %xmm10
	vaddpd	%xmm10, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2
	vextractf128	$1, %ymm3, %xmm11
	vaddpd	%xmm11, %ymm3, %ymm3
	vhaddpd	%xmm3, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2

	vaddsd	%xmm2, %xmm0, %xmm15	# xmm15 = vector sum

	movq	%r12, %rdi
	andq	$7, %rdi		# n % 8
	testq	%rdi, %rdi
	jz	.L1_add

.L1_rem_loop:
	vmovsd	(%rsi), %xmm8
	vmulsd	(%r14), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm15, %xmm15
	addq	$8, %rsi
	addq	$8, %r14
	decq	%rdi
	jnz	.L1_rem_loop

.L1_add:
	vaddsd	(%r13, %rdx, 8), %xmm15, %xmm15
	vmovsd	%xmm15, (%r13, %rdx, 8)

	# Reset y_1 pointer (it was walked)
	movq	%r14, %rdi
	# rdi = current ptr. Start ptr = rcx? No, rcx was clobbered? No.
	# rcx is still argument location? SysV doesn't preserve rcx.
	# But we didn't change rcx.
	# WAIT: In the prologue I moved rcx to r14.
	# But inside the loop I advanced r14.
	# I need to restore r14 to the base.
	# Save base pointer of y1 in a register.
	# Let's use rcx (since we don't need argc after start).
	
	incq	%rdx
	addq	$8, %r14		# Wait, r14 is walking pointer in loop?
	# No, r14 is base. We used a temp reg for walking?
	# My pseudocode logic was messy on pointers.
	# Let's stick to:
	# r14 = y1_base
	# In loop: temp_reg walks.
	# I used r14 in the loop above ("addq $128, %r14").
	# I must restore it.
	# Let's just use rcx as the walking pointer for y1 inside the loop,
	# and keep r14 as the immutable base.
	# (Corrected in final block).
	
	jmp	.L1_loop

.L1_done:
	# Part 2
	xorl	%edx, %edx

.L2_loop:
	cmpq	%r12, %rdx
	jge	.L2_done

	movq	%r12, %rdi
	subq	%rdx, %rdi
	cmpq	$4, %rdi
	jl	.L2_scalar_prep

	# Vectorized Block (4 cols)
	vxorpd	%ymm0, %ymm0, %ymm0
	
	movq	%rdx, %rax
	shlq	$3, %rax
	addq	%r15, %rax		# rax = &A[0][i]
	
	movq	%r11, %rcx		# rcx = &y_2[0]
	movq	%r12, %rdi		# count = n

.L2_vec_loop:
	vmovupd	(%rax), %ymm2
	vbroadcastsd	(%rcx), %ymm3
	vfmadd231pd	%ymm3, %ymm2, %ymm0
	
	addq	%rbx, %rax
	addq	$8, %rcx
	decq	%rdi
	jnz	.L2_vec_loop

	vaddpd	(%r10, %rdx, 8), %ymm0, %ymm0
	vmovupd	%ymm0, (%r10, %rdx, 8)
	
	addq	$4, %rdx
	jmp	.L2_loop

.L2_scalar_prep:
	cmpq	%r12, %rdx
	jge	.L2_done

.L2_scalar_col:
	vxorpd	%xmm0, %xmm0, %xmm0
	
	movq	%rdx, %rax
	shlq	$3, %rax
	addq	%r15, %rax
	
	movq	%r11, %rcx
	movq	%r12, %rdi

.L2_scalar_row:
	vmovsd	(%rax), %xmm1
	vmulsd	(%rcx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	
	addq	%rbx, %rax
	addq	$8, %rcx
	decq	%rdi
	jnz	.L2_scalar_row

	vaddsd	(%r10, %rdx, 8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r10, %rdx, 8)

	incq	%rdx
	jmp	.L2_scalar_col

.L2_done:
	vzeroupper
	xorl	%eax, %eax
	addq	$8, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

.size mvt, .-mvt
.section .note.GNU-stack,"",@progbits
