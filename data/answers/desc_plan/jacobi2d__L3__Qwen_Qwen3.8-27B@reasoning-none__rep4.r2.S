	.file	"jacobi2d.s"
	.text
	.globl	jacobi2d
	.type	jacobi2d, @function
	.section	.rodata
.LC_0_2:
	.quad	0x3fc999999999999a	# 0.2

	.text
jacobi2d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Setup
	movq	%rdi, %r15		# tsteps
	movq	%rsi, %r14		# n
	movq	%rdx, %r12		# A
	movq	%rcx, %r13		# B

	# Load constant 0.2 into %xmm5
	movsd	.LC_0_2(%rip), %xmm5

	# row stride = n * 8
	movq	%r14, %r10
	shlq	$3, %r10

.Lstep_loop:
	# Pass 1: update B from A
	# src = A (%r12), dest = B (%r13)
	
	movq	$1, %r11		# i = 1
.Lrow1:
	cmpq	%r14, %r11
	jge	.Lpass1_done

	# Compute base offsets for row i-1, i, i+1 in src, and row i in dest
	# offset for row (i-1): (i-1)*n*8
	movq	%r11, %r8
	decq	%r8
	imulq	%r14, %r8
	shlq	$3, %r8
	addq	%r12, %r8		# src_row_up = src + (i-1)*n*8

	# offset for row i: i*n*8
	movq	%r11, %r9
	imulq	%r14, %r9
	shlq	$3, %r9
	addq	%r12, %r9		# src_row_center = src + i*n*8
	# dest_row_center = dest + i*n*8 (same offset from dest base)
	movq	%r9, %rax
	lea	(%r13,%rax), %rax	# %rax = dest + i*n*8

	# offset for row (i+1): (i+1)*n*8
	addq	%r10, %r8		# src_row_down = src_row_up + n*8 = src + (i+1)*n*8

	movq	$1, %r8		# j = 1
.Lcol1:
	cmpq	%r14, %r8
	jge	.Lnext_row1

	# col_offset = j * 8
	movq	%r8, %rax
	shlq	$3, %rax

	# center: src_row_center + col_offset
	movsd	(%r9,%rax), %xmm0

	# up: src_row_up + col_offset
	movsd	(%r9,%rax), %xmm1	# Wait, %r9 is src_row_center. Up is src_row_up.
	# Let's re-assign registers for clarity or compute differently.
	# Let's use:
	# %r8: src_row_up
	# %r9: src_row_center
	# %r10: row_stride (n*8)
	# %r11: i
	# %r13: dest_base
	# We need src_row_down. Let's keep it in a register or compute.
	# I used %r8 for up, but I overwrote it with j loop counter.
	# Let's re-plan registers for the inner loop.
	
	# Registers available: %r12 (src_base), %r13 (dest_base), %r14 (n), %r10 (row_stride)
	# Let's use:
	# %r12: src_base
	# %r13: dest_base
	# %r14: n
	# %r10: row_stride (n*8)
	# %r11: i (row index)
	# %r8: j (col index)
	# %rax, %rbx, %rcx, %rdx, %rsi, %rdi are volatile or used for temps.
	# Let's use %rbx for src_row_up, %rcx for src_row_center, %rdx for src_row_down, %rsi for dest_row_center.
	
	# But %rbx, %rcx, %rdx, %rsi are not saved. I need to save them or use different ones.
	# I saved %rbx, %r12, %r13, %r14, %r15.
	# I did NOT save %rcx, %rdx, %rsi, %rdi, %rax.
	# %rdi, %rsi, %rdx, %rcx are input registers, they are clobbered.
	# I should save more registers or be very careful.
	# Let's save %rbx, %r12, %r13, %r14, %r15, %rbp.
	# I can use %r8-%r11 freely (volatile).
	# I can use %rax, %rbx (if saved), %rcx, %rdx, %rsi, %rdi.
	# Since I need to preserve the base pointers for A and B across the whole function, I keep them in %r12 and %r13.
	# But for the inner loop, I need to calculate addresses.
	
	# Let's restart the register allocation for the inner loop to be safe.
	# Saved: %rbp, %rbx, %r12, %r13, %r14, %r15
	# Volatile: %rax, %rcx, %rdx, %rsi, %rdi, %r8, %r9, %r10, %r11
	# %r10 was used for row_stride, but it's volatile. I can recompute or save it.
	# Let's use %r10 for row_stride and not touch it in the inner loop.
	# I will use:
	# %r8: j (column index)
	# %r9: i (row index) - actually %r11 was used for i. Let's use %r9 for i.
	# %rax: temporary pointer/offset
	# %rbx: src_row_up
	# %rcx: src_row_center
	# %rdx: src_row_down
	# %rsi: dest_row_center
	# %rdi: temporary (maybe not needed)
	
	# Let's rewrite the loop structure.
	
.Lstep_loop:
	# Pass 1: B from A
	movq	%r12, %rbx		# src_base = A
	movq	%r13, %rcx		# dest_base = B
	movq	%rbx, %r10		# Wait, %r10 is for stride.
	
	# Let's just use the volatile registers for the loop variables and pointers.
	# %r12 = A, %r13 = B (saved)
	# %r14 = n (saved)
	# %r15 = tsteps (saved)
	# %r10 = n*8 (computed once, can be volatile if we recompute, but let's keep it)
	
	# Row loop
	movq	$1, %r9		# i = 1
.Lrow1:
	cmpq	%r14, %r9
	jge	.Lpass1_done
	
	# Compute row pointers
	# up = src + (i-1)*n*8
	movq	%r9, %rax
	decq	%rax
	imulq	%r14, %rax
	shlq	$3, %rax
	lea	(%r12,%rax), %rbx	# %rbx = src_row_up
	
	# center = src + i*n*8
	addq	%r14, %rax		# i*n (since (i-1)*n + n = i*n)
	shlq	$3, %rax
	lea	(%r12,%rax), %rcx	# %rcx = src_row_center
	lea	(%r13,%rax), %rdx	# %rdx = dest_row_center
	
	# down = src + (i+1)*n*8
	addq	%r14, %rax		# (i+1)*n
	shlq	$3, %rax
	lea	(%r12,%rax), %rsi	# %rsi = src_row_down
	
	# Column loop
	movq	$1, %r8		# j = 1
.Lcol1:
	cmpq	%r14, %r8
	jge	.Lnext_row1
	
	# col_offset = j * 8
	movq	%r8, %rax
	shlq	$3, %rax
	
	# center
	movsd	(%rcx,%rax), %xmm0
	
	# up
	movsd	(%rbx,%rax), %xmm1
	
	# down
	movsd	(%rsi,%rax), %xmm2
	
	# left: j-1
	movq	%r8, %rax
	decq	%rax
	shlq	$3, %rax
	movsd	(%rcx,%rax), %xmm3
	
	# right: j+1
	movq	%r8, %rax
	incq	%rax
	shlq	$3, %rax
	movsd	(%rcx,%rax), %xmm4
	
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
	jmp	.Lcol1

.Lnext_row1:
	addq	$1, %r9
	jmp	.Lrow1

.Lpass1_done:
	# Swap A and B for next pass
	xchgq	%r12, %r13
	
	# Pass 2: A from B (which is now in %r12)
	# Same logic, but src is %r12, dest is %r13
	movq	$1, %r9		# i = 1
.Lrow2:
	cmpq	%r14, %r9
	jge	.Lpass2_done
	
	movq	%r9, %rax
	decq	%rax
	imulq	%r14, %rax
	shlq	$3, %rax
	lea	(%r12,%rax), %rbx	# %rbx = src_row_up
	
	addq	%r14, %rax
	shlq	$3, %rax
	lea	(%r12,%rax), %rcx	# %rcx = src_row_center
	lea	(%r13,%rax), %rdx	# %rdx = dest_row_center
	
	addq	%r14, %rax
	shlq	$3, %rax
	lea	(%r12,%rax), %rsi	# %rsi = src_row_down
	
	movq	$1, %r8		# j = 1
.Lcol2:
	cmpq	%r14, %r8
	jge	.Lnext_row2
	
	movq	%r8, %rax
	shlq	$3, %rax
	
	movsd	(%rcx,%rax), %xmm0
	movsd	(%rbx,%rax), %xmm1
	movsd	(%rsi,%rax), %xmm2
	
	movq	%r8, %rax
	decq	%rax
	shlq	$3, %rax
	movsd	(%rcx,%rax), %xmm3
	
	movq	%r8, %rax
	incq	%rax
	shlq	$3, %rax
	movsd	(%rcx,%rax), %xmm4
	
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0
	mulsd	%xmm5, %xmm0
	
	movq	%r8, %rax
	shlq	$3, %rax
	movsd	%xmm0, (%rdx,%rax)
	
	addq	$1, %r8
	jmp	.Lcol2

.Lnext_row2:
	addq	$1, %r9
	jmp	.Lrow2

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
