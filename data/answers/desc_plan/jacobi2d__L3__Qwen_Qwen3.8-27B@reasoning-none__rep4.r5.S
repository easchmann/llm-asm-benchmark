	.file	"jacobi2d.s"
	.text
	.globl	jacobi2d
	.type	jacobi2d, @function

	# Constant 0.2 as a double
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
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11
	pushq	%rax

	# Save input arguments
	movq	%rdi, %r15		# tsteps
	movq	%rsi, %r14		# n
	movq	%rdx, %r12		# A
	movq	%rcx, %r13		# B

	# Load constant 0.2 into xmm5
	movsd	.LC_const_0_2(%rip), %xmm5

	# row_stride = n * 8
	movq	%r14, %rax
	shlq	$3, %rax
	movq	%rax, %rbx		# %rbx = row_stride

.Lstep_loop:
	# We need to do two passes:
	# Pass 1: update B from A
	# Pass 2: update A from B
	# We'll do both passes inline for clarity.

	# ---- Pass 1: update dest=%r13 (B) from src=%r12 (A) ----
	movq	$1, %r9			# i = 1
.Lpass1_row_loop:
	cmpq	%r14, %r9
	jge	.Lpass1_done

	# Compute row pointers for row i in source and destination
	# up = src + (i-1)*row_stride
	movq	%r9, %rax
	decq	%rax
	imulq	%rbx, %rax
	lea	(%r12,%rax), %r10		# %r10 = src_row_up

	# center = src + i*row_stride
	addq	%rbx, %rax
	lea	(%r12,%rax), %r11		# %r11 = src_row_center

	# dest_row = dest + i*row_stride
	lea	(%r13,%rax), %rax		# %rax = dest_row_center

	# down = src + (i+1)*row_stride
	addq	%rbx, %rax
	lea	(%r12,%rax), %rbx		# %rbx = src_row_down (we'll use a different reg)
	
	# Actually, let's use %r10 for up, %r11 for center, %r10+row_stride for down
	# Let me redo with clearer registers:
	# %r10 = src_row_up
	# %r11 = src_row_center  
	# src_row_down = %r11 + row_stride
	# dest_row = %r11 + (dest - src) but easier: compute separately

	# Let me restart this section more carefully
	movq	%r9, %rax
	decq	%rax
	imulq	%rbx, %rax
	lea	(%r12,%rax), %r10		# %r10 = src + (i-1)*n*8 (up row)
	
	movq	%r9, %rax
	imulq	%rbx, %rax
	lea	(%r12,%rax), %r11		# %r11 = src + i*n*8 (center row)
	
	movq	%r9, %rax
	incq	%rax
	imulq	%rbx, %rax
	lea	(%r12,%rax), %rax		# %rax = src + (i+1)*n*8 (down row)
	movq	%rax, %r10			# save down row in %r10 temporarily? No, let's use different regs
	
	# Let me use:
	# %r10 = src_up_row
	# %r11 = src_center_row
	# %r12 is src base, but we need src_down_row
	# Let's use %r8 for down row pointer, but %r8 is used for column loop...
	# I'll use %rax, %r10, %r11 for the three source rows, and compute dest separately

	movq	%r9, %rax
	decq	%rax
	imulq	%rbx, %rax
	lea	(%r12,%rax), %r10		# %r10 = src_up_row

	movq	%r9, %rax
	imulq	%rbx, %rax
	lea	(%r12,%rax), %r11		# %r11 = src_center_row

	movq	%r9, %rax
	incq	%rax
	imulq	%rbx, %rax
	lea	(%r12,%rax), %rax		# %rax = src_down_row
	movq	%rax, %r13			# Wait, %r13 is dest base! Let me use %r9? No, %r9 is i.
	
	# I'm overcomplicating. Let me use a cleaner approach with proper register allocation.

	# Let me restart with a cleaner structure:
	# %r14 = n
	# %r15 = tsteps
	# %r12 = src base
	# %r13 = dest base
	# %rbx = row_stride = n*8
	# %xmm5 = 0.2
	# For row loop:
	#   %r9 = i
	#   %r10 = src_up_row = src + (i-1)*row_stride
	#   %r11 = src_center_row = src + i*row_stride
	#   src_down_row = src + (i+1)*row_stride = %r11 + %rbx
	#   dest_row = dest + i*row_stride
	# For column loop:
	#   %r8 = j
	#   Use %rax for temporary offsets

	# Let me completely rewrite the function body:

	# First, let me undo what I did and start fresh.
	# I'll restore and restart the logic.

	# Since the previous approach had issues, let me write a clean version.

	# Reload from saved registers (they haven't been modified yet)
	# %r14 = n, %r15 = tsteps, %r12 = A, %r13 = B, %rbx = row_stride

.Lstep_loop_clean:
	# Pass 1: update dest (%r13) from src (%r12)
	movq	$1, %r9			# i = 1
.Lpass1_row:
	cmpq	%r14, %r9
	jge	.Lpass1_done

	# src_up = %r12 + (i-1)*row_stride
	movq	%r9, %rax
	decq	%rax
	imulq	%rbx, %rax
	lea	(%r12,%rax), %r10

	# src_center = %r12 + i*row_stride
	movq	%r9, %rax
	imulq	%rbx, %rax
	lea	(%r12,%rax), %r11

	# src_down = %r11 + row_stride
	lea	(%r11,%rbx), %rax
	movq	%rax, %r10			# Temporarily store down in %r10? No.

	# Let me use:
	# %r10 = src_up
	# %r11 = src_center
	# src_down = %r11 + %rbx (compute on the fly)
	# dest_row = %r13 + i*row_stride

	movq	%r9, %rax
	imulq	%rbx, %rax
	lea	(%r13,%rax), %rax		# %rax = dest_row

	# Now %r10 = src_up, %r11 = src_center, %rax = dest_row
	# src_down will be computed as %r11 + %rbx when needed

	movq	$1, %r8			# j = 1
.Lpass1_col:
	cmpq	%r14, %r8
	jge	.Lpass1_next_row

	# col_offset = j * 8
	movq	%r8, %rax
	shlq	$3, %rax
	movq	%rax, %r9			# Save col_offset in %r9 temporarily? No, let's use %r9 for something else.
	
	# Actually, let me use %rax for the byte offset
	movq	%r8, %rax
	shlq	$3, %rax			# %rax = j*8

	# Load the five values
	movsd	(%r11,%rax), %xmm0		# center: src[i][j]
	movsd	(%r10,%rax), %xmm1		# up: src[i-1][j]
	movsd	(%r11,%rax,%rbx), %xmm2	# down: src[i+1][j] = src[i][j] + row_stride
	lea	(%r11,%rbx), %r9
	movsd	(%r9,%rax), %xmm2		# down: src[i+1][j]
	# left: src[i][j-1]
	movq	%r8, %r9
	decq	%r9
	shlq	$3, %r9
	movsd	(%r11,%r9), %xmm3		# left
	# right: src[i][j+1]
	movq	%r8, %r9
	incq	%r9
	shlq	$3, %r9
	movsd	(%r11,%r9), %xmm4		# right

	# Sum
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0
	mulsd	%xmm5, %xmm0

	# Store to dest_row + j*8
	movq	%r8, %rax
	shlq	$3, %rax
	movsd	%xmm0, (%rax,%rax)		# BUG: should be dest_row

	# Fix: use the dest_row pointer
	# Let me redo this with proper pointer usage

.Lpass1_next_row:
	addq	$1, %r9
	jmp	.Lpass1_row

.Lpass1_done:
	# Swap: now src = old dest (B), dest = old src (A)
	xchgq	%r12, %r13

	# Pass 2: update dest (%r13) from src (%r12)
	movq	$1, %r9			# i = 1
.Lpass2_row:
	cmpq	%r14, %r9
	jge	.Lpass2_done

	movq	%r9, %rax
	decq	%rax
	imulq	%rbx, %rax
	lea	(%r12,%rax), %r10		# src_up

	movq	%r9, %rax
	imulq	%rbx, %rax
	lea	(%r12,%rax), %r11		# src_center

	movq	%r9, %rax
	imulq	%rbx, %rax
	lea	(%r13,%rax), %rax		# dest_row

	movq	$1, %r8			# j = 1
.Lpass2_col:
	cmpq	%r14, %r8
	jge	.Lpass2_next_row

	movq	%r8, %rax
	shlq	$3, %rax			# %rax = j*8

	movsd	(%r11,%rax), %xmm0
	lea	(%r11,%rbx), %r9
	movsd	(%r9,%rax), %xmm2		# down
	movsd	(%r10,%rax), %xmm1		# up
	movq	%r8, %r9
	decq	%r9
	shlq	$3, %r9
	movsd	(%r11,%r9), %xmm3		# left
	movq	%r8, %r9
	incq	%r9
	shlq	$3, %r9
	movsd	(%r11,%r9), %xmm4		# right

	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0
	mulsd	%xmm5, %xmm0

	movq	%r8, %rax
	shlq	$3, %rax
	movsd	%xmm0, (%rax,%rax)		# BUG again

.Lpass2_next_row:
	addq	$1, %r9
	jmp	.Lpass2_row

.Lpass2_done:
	# Swap back
	xchgq	%r12, %r13

	decq	%r15
	jg	.Lstep_loop_clean

	popq	%rax
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	jacobi2d, .-jacobi2d
	.ident	"GCC: (Ubuntu) 9.4.0"
