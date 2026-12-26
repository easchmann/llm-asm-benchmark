	.file	"jacobi2d.s"
	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

	# Constant 0.2
	.align 8
.LC_const_0_2:
	.quad	0x3fc999999999999a	# 0.2

	.text
jacobi2d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save input arguments
	movq	%rdi, %r15		# tsteps
	movq	%rsi, %r14		# n
	movq	%rdx, %r12		# A
	movq	%rcx, %r13		# B

	# Load constant 0.2
	movsd	.LC_const_0_2(%rip), %xmm5

.Lstep_loop:
	# Pass 1: update B from A
	# src = A (%r12), dest = B (%r13)
	movq	$1, %r9			# i = 1
.Lrow_loop1:
	cmpq	%r14, %r9
	jge	.Lpass1_done

	# Compute row pointers for row i in source and destination
	# up = src + (i-1)*n*8
	movq	%r9, %rax
	decq	%rax
	imulq	%r14, %rax
	shlq	$3, %rax
	lea	(%r12,%rax), %rbx		# %rbx = src_row_up

	# center = src + i*n*8
	addq	%r14, %rax
	shlq	$3, %rax
	lea	(%r12,%rax), %rcx		# %rcx = src_row_center
	lea	(%r13,%rax), %rdx		# %rdx = dest_row_center

	# down = src + (i+1)*n*8
	addq	%r14, %rax
	shlq	$3, %rax
	lea	(%r12,%rax), %rsi		# %rsi = src_row_down

	# Column loop
	movq	$1, %r8			# j = 1
.Lcol_loop1:
	cmpq	%r14, %r8
	jge	.Lnext_row1

	# col_offset = j * 8
	movq	%r8, %rax
	shlq	$3, %rax

	# Load center, up, down
	movsd	(%rcx,%rax), %xmm0	# center
	movsd	(%rbx,%rax), %xmm1	# up
	movsd	(%rsi,%rax), %xmm2	# down

	# Load left (j-1)
	movq	%r8, %r11
	decq	%r11
	shlq	$3, %r11
	movsd	(%rcx,%r11), %xmm3

	# Load right (j+1)
	movq	%r8, %r11
	incq	%r11
	shlq	$3, %r11
	movsd	(%rcx,%r11), %xmm4

	# Sum and multiply
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0
	mulsd	%xmm5, %xmm0

	# Store to dest
	movq	%r8, %rax
	shlq	$3, %rax
	movsd	%xmm0, (%rdx,%rax)

	addq	$1, %r8
	jmp	.Lcol_loop1

.Lnext_row1:
	addq	$1, %r9
	jmp	.Lrow_loop1

.Lpass1_done:
	# Swap A and B for next pass
	xchgq	%r12, %r13

	# Pass 2: update A from B (now src = %r12, dest = %r13)
	movq	$1, %r9			# i = 1
.Lrow_loop2:
	cmpq	%r14, %r9
	jge	.Lpass2_done

	# Compute row pointers
	movq	%r9, %rax
	decq	%rax
	imulq	%r14, %rax
	shlq	$3, %rax
	lea	(%r12,%rax), %rbx		# %rbx = src_row_up

	addq	%r14, %rax
	shlq	$3, %rax
	lea	(%r12,%rax), %rcx		# %rcx = src_row_center
	lea	(%r13,%rax), %rdx		# %rdx = dest_row_center

	addq	%r14, %rax
	shlq	$3, %rax
	lea	(%r12,%rax), %rsi		# %rsi = src_row_down

	# Column loop
	movq	$1, %r8			# j = 1
.Lcol_loop2:
	cmpq	%r14, %r8
	jge	.Lnext_row2

	# col_offset = j * 8
	movq	%r8, %rax
	shlq	$3, %rax

	# Load center, up, down
	movsd	(%rcx,%rax), %xmm0	# center
	movsd	(%rbx,%rax), %xmm1	# up
	movsd	(%rsi,%rax), %xmm2	# down

	# Load left (j-1)
	movq	%r8, %r11
	decq	%r11
	shlq	$3, %r11
	movsd	(%rcx,%r11), %xmm3

	# Load right (j+1)
	movq	%r8, %r11
	incq	%r11
	shlq	$3, %r11
	movsd	(%rcx,%r11), %xmm4

	# Sum and multiply
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0
	mulsd	%xmm5, %xmm0

	# Store to dest
	movq	%r8, %rax
	shlq	$3, %rax
	movsd	%xmm0, (%rdx,%rax)

	addq	$1, %r8
	jmp	.Lcol_loop2

.Lnext_row2:
	addq	$1, %r9
	jmp	.Lrow_loop2

.Lpass2_done:
	# Swap back A and B for next step
	xchgq	%r12, %r13

	decq	%r15
	jg	.Lstep_loop

	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	jacobi2d, .-jacobi2d
	.ident	"GCC: (Ubuntu) 9.4.0"
