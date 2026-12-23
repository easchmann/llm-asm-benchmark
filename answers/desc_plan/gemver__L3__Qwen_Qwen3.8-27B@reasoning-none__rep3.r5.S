	.text
	.globl gemver
	.type gemver, @function
	.p2align 4

gemver:
	# Prologue
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Map arguments
	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# A
	movq	%rdx, %r14		# u1
	movq	%rcx, %r15		# v1
	movq	%r8, %rbx		# u2
	movq	%r9, %r11		# v2
	movq	8(%rbp), %r10		# w
	movq	16(%rbp), %r9		# x
	movq	24(%rbp), %r8		# y
	movq	32(%rbp), %rdx		# z

	# Save alpha and beta on stack (before allocating t)
	# rbp points to saved rbx. We can use space below rbp? No.
	# Let's just keep them in xmm0 and xmm1, and be careful not to clobber them.
	# We will use xmm6 and xmm7 for alpha and beta to keep xmm0/xmm1 free or just use them as is.
	# Let's copy to xmm6 (alpha) and xmm7 (beta) for safety, assuming xmm6/7 are clobberable.
	vmovsd	%xmm0, %xmm6		# alpha
	vmovsd	%xmm1, %xmm7		# beta

	# Allocate t on stack (n doubles, 16-byte aligned)
	movq	%r12, %rax
	imulq	$8, %rax
	addq	$15, %rax
	andq	$-16, %rax
	subq	%rax, %rsp
	movq	%rsp, %r11		# r11 = t base (reuse, v2 no longer needed)

	# ============================================================
	# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ============================================================
	movq	$0, %rax
.Ls1_loop:
	cmpq	%r12, %rax
	jge	.Lstep1_done

	# Compute A row pointer: A + i*n*8
	movq	%r12, %rcx
	imulq	%rax, %rcx
	shlq	$3, %rcx
	addq	%r13, %rcx		# rcx = A + i*n*8

	vbroadcastsd	(%r14, %rax, 8), %ymm0	# u1[i]
	vbroadcastsd	(%rbx, %rax, 8), %ymm1	# u2[i]

	movq	$0, %r10		# j
.Ls1_inner:
	movq	%r10, %rsi
	addq	$3, %rsi
	cmpq	%r12, %rsi
	jge	.Ls1_tail

	vmovupd	(%rcx, %r10, 8), %ymm2
	vmovupd	(%r15, %r10, 8), %ymm3
	vmovupd	(%r11, %r10, 8), %ymm4

	vmulpd	%ymm0, %ymm3, %ymm5
	vmulpd	%ymm1, %ymm4, %ymm6
	vaddpd	%ymm5, %ymm6, %ymm7
	vaddpd	%ymm2, %ymm7, %ymm2
	vmovupd	%ymm2, (%rcx, %r10, 8)

	addq	$4, %r10
	jmp	.Ls1_inner

.Ls1_tail:
	cmpq	%r12, %r10
	jge	.Ls1_next_i

	vmovsd	(%rcx, %r10, 8), %xmm2
	vmovsd	(%r15, %r10, 8), %xmm3
	vmovsd	(%r11, %r10, 8), %xmm4
	vmulsd	%xmm0, %xmm3, %xmm5
	vmulsd	%xmm1, %xmm4, %xmm6
	vaddsd	%xmm5, %xmm6, %xmm7
	vaddsd	%xmm2, %xmm7, %xmm2
	vmovsd	%xmm2, (%rcx, %r10, 8)

	addq	$1, %r10
	jmp	.Ls1_tail

.Ls1_next_i:
	addq	$1, %rax
	jmp	.Ls1_loop

.Lstep1_done:
	# ============================================================
	# Step 2: t = A^T * y, then x += beta*t + z
	# ============================================================

	# Initialize t to zero (vectorized)
	vorpd	%ymm0, %ymm0, %ymm0
	movq	$0, %rcx
.Ls2_init:
	movq	%rcx, %rax
	addq	$3, %rax
	cmpq	%r12, %rax
	jge	.Ls2_init_tail
	vmovupd	%ymm0, (%r11, %rcx, 8)
	addq	$4, %rcx
	jmp	.Ls2_init
.Ls2_init_tail:
	cmpq	%r12, %rcx
	jge	.Ls2_init_done
	vmovupd	%xmm0, (%r11, %rcx, 8)
	addq	$1, %rcx
	jmp	.Ls2_init_tail
.Ls2_init_done:

	# Compute t = A^T * y
	# t[i] = sum_j A[j][i] * y[j]
	# Iterate over j (rows of A), accumulate into t
	movq	$0, %rax		# j
.Ls2_compute_loop:
	cmpq	%r12, %rax
	jge	.Ls2_compute_done

	vbroadcastsd	(%r8, %rax, 8), %ymm0	# y[j]

	# A row base: A + j*n*8
	movq	%r12, %rcx
	imulq	%rax, %rcx
	shlq	$3, %rcx
	addq	%r13, %rcx		# A row base for row j

	movq	$0, %r10		# i
.Ls2_inner:
	movq	%r10, %rsi
	addq	$3, %rsi
	cmpq	%r12, %rsi
	jge	.Ls2_inner_tail

	vmovupd	(%rcx, %r10, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r11, %r10, 8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r11, %r10, 8)

	addq	$4, %r10
	jmp	.Ls2_inner

.Ls2_inner_tail:
	cmpq	%r12, %r10
	jge	.Ls2_next_j

	vmovupd	(%rcx, %r10, 8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovupd	(%r11, %r10, 8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovupd	%xmm2, (%r11, %r10, 8)

	addq	$1, %r10
	jmp	.Ls2_inner_tail

.Ls2_next_j:
	addq	$1, %rax
	jmp	.Ls2_compute_loop

.Ls2_compute_done:

	# x += beta * t + z
	# Load beta from xmm7
	vbroadcastsd	%xmm7, %ymm0

	movq	$0, %rcx
.Ls2_update_x:
	movq	%rcx, %rax
	addq	$3, %rax
	cmpq	%r12, %rax
	jge	.Ls2_update_x_tail

	vmovupd	(%r11, %rcx, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rdx, %rcx, 8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%r9, %rcx, 8), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r9, %rcx, 8)

	addq	$4, %rcx
	jmp	.Ls2_update_x

.Ls2_update_x_tail:
	cmpq	%r12, %rcx
	jge	.Lstep2_done

	vmovupd	(%r11, %rcx, 8), %xmm1
	vmulsd	%xmm7, %xmm1, %xmm1
	vmovupd	(%rdx, %rcx, 8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovupd	(%r9, %rcx, 8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovupd	%xmm3, (%r9, %rcx, 8)

	addq	$1, %rcx
	jmp	.Ls2_update_x_tail

.Lstep2_done:

	# ============================================================
	# Step 3: w += alpha * (A * x)
	# ============================================================
	# Compute u = A * x, then w += alpha * u
	# u[i] = sum_j A[i][j] * x[j]
	# We don't have a separate u array. We can compute the dot product for each i
	# and update w[i] directly.
	# w[i] += alpha * (sum_j A[i][j] * x[j])

	movq	$0, %rax		# i (row index)
.Ls3_loop:
	cmpq	%r12, %rax
	jge	.Lstep3_done

	# A row base: A + i*n*8
	movq	%r12, %rcx
	imulq	%rax, %rcx
	shlq	$3, %rcx
	addq	%r13, %rcx		# A row base

	# Initialize dot product to 0
	vorpd	%ymm1, %ymm1, %ymm1	# ymm1 = 0.0

	movq	$0, %r10		# j (col index)
.Ls3_inner:
	movq	%r10, %rsi
	addq	$3, %rsi
	cmpq	%r12, %rsi
	jge	.Ls3_tail

	vmovupd	(%rcx, %r10, 8), %ymm2	# A[i][j..j+3]
	vmovupd	(%r9, %r10, 8), %ymm3	# x[j..j+3]
	vmulpd	%ymm2, %ymm3, %ymm2	# A*x
	vaddpd	%ymm1, %ymm2, %ymm1	# accumulate

	addq	$4, %r10
	jmp	.Ls3_inner

.Ls3_tail:
	cmpq	%r12, %r10
	jge	.Ls3_reduce

	vmovupd	(%rcx, %r10, 8), %xmm2	# A[i][j]
	vmovupd	(%r9, %r10, 8), %xmm3	# x[j]
	vmulpd	%xmm2, %xmm3, %xmm2	# A*x
	# Convert xmm2 to ymm2 (zero extended) and add to ymm1
	vunpcklpd	%xmm2, %xmm2, %ymm2
	vextractf128	$0, %ymm2, %xmm2 ; not needed, just add lower half
	# Actually, vmulpd on xmm produces xmm. We need to add to ymm.
	# Let's just do scalar adds for the tail to avoid complexity.
	# Or: vinsertf128?
	# Simpler: vaddsd for each element.
	vaddsd	%xmm2, %xmm1, %xmm1	# Wait, xmm1 is lower 64 bits of ymm1?
	# ymm1 contains the sum of the main loop (4 elements).
	# The tail has 1-3 elements.
	# Let's just reduce ymm1 to a scalar, add the tail elements, then scale and update w.
	# To avoid mixing, let's just do the tail elements into a separate scalar accumulator.
	# But we already have ymm1 for the main part.
	# Let's just finish the tail loop, then reduce ymm1 to scalar, add tail sum.

.Ls3_tail_loop:
	cmpq	%r12, %r10
	jge	.Ls3_reduce

	vmovupd	(%rcx, %r10, 8), %xmm2
	vmovupd	(%r9, %r10, 8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4	# xmm4 is tail accumulator? We need to init it.

	addq	$1, %r10
	jmp	.Ls3_tail_loop

	# Let's restructure: initialize xmm4 to 0 before tail loop.
	# This is getting messy. Let's just do the dot product entirely in scalars for the tail?
	# No, the main loop uses ymm1. The tail needs to add to ymm1.
	# Let's just use vaddpd on the lower 128 bits.
	# We need to initialize a vector for the tail sum, or just add directly.
	# Let's restart the tail handling properly.

.Ls3_tail:
	vorpd	%xmm4, %xmm4, %xmm4	# tail accumulator
.Ls3_tail_loop:
	cmpq	%r12, %r10
	jge	.Ls3_reduce

	vmovupd	(%rcx, %r10, 8), %xmm2
	vmovupd	(%r9, %r10, 8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4

	addq	$1, %r10
	jmp	.Ls3_tail_loop

.Ls3_reduce:
	# Reduce ymm1 to scalar
	vextractf128	$1, %ymm1, %xmm2	# upper 128 bits
	vaddpd	%xmm1, %xmm2, %xmm1	# sum of 4 elements in xmm1
	vaddsd	%xmm0, %xmm2, %xmm1	# No, vextractf128 puts in xmm2. vaddpd xmm1, xmm2 -> xmm1 has sum of all 4.
	# Wait:
	# ymm1 = [a, b, c, d]
	# xmm1 = [a, b]
	# xmm2 = [c, d]
	# xmm1 += xmm2 -> [a+c, b+d]
	# Now need to sum a+c and b+d.
	vextractf128	$1, %ymm1, %xmm2	# upper: c, d
	vaddpd	%xmm1, %xmm2, %xmm1	# lower: a+c, b+d
	# Now xmm1 = [a+c, b+d]. Need to add them.
	# Use haddpd? Or just extract one and add.
	vhaddpd	%xmm1, %xmm1, %xmm1	# [a+c+b+d, ...]
	# Now xmm0 of xmm1 has the total sum of the main loop.
	
	# Add tail accumulator (xmm4)
	vaddsd	%xmm4, %xmm1, %xmm1

	# w[i] += alpha * dot
	vmovupd	(%r10, %rax, 8), %xmm2	# w[i] -- WRONG ADDRESS. w is in r10.
	# w[i] is at (%r10, %rax, 8)
	vmovupd	(%r10, %rax, 8), %xmm2
	vmulsd	%xmm6, %xmm1, %xmm1	# alpha * dot
	vaddsd	%xmm2, %xmm1, %xmm2	# w[i] + alpha*dot
	vmovupd	%xmm2, (%r10, %rax, 8)

	addq	$1, %rax
	jmp	.Ls3_loop

.Lstep3_done:
	# Epilogue
	movq	%rbp, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size gemver, .-gemver
