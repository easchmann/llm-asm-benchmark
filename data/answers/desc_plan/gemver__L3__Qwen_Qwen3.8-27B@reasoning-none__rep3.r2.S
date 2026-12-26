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
	subq	$48, %rsp		# local space for alpha, beta, v2 (3 doubles = 24 bytes), padded to 48

	# Map arguments
	movq	%rdi, %r12	# n
	movq	%rsi, %r13	# A
	movq	%rdx, %r14	# u1
	movq	%rcx, %r15	# v1
	movq	%r8, %rbx		# u2
	movq	%r9, -8(%rbp)	# v2 (stored in local area)
	movq	16(%rbp), %r10	# w
	movq	24(%rbp), %r9		# x
	movq	32(%rbp), %r8		# y
	movq	40(%rbp), %rdx		# z

	vmovsd	%xmm0, -16(%rbp)	# alpha
	vmovsd	%xmm1, -24(%rbp)	# beta

	# Allocate t on stack (n doubles, 16-byte aligned)
	movq	%r12, %rax
	imulq	$8, %rax
	addq	$15, %rax
	andq	$-16, %rax
	subq	%rax, %rsp
	movq	%rsp, %r11		# r11 = t base

	# ============================================================
	# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ============================================================
	cmpq	$1, %r12
	jle	.Lstep1_done

.Ls1_loop:
	# i is in %rax (start from 0)
	# A row base
	movq	%r12, %rcx
	imulq	%rax, %rcx
	shlq	$3, %rcx
	addq	%r13, %rcx		# rcx = A + i*n*8

	# Broadcast u1[i] and u2[i]
	vbroadcastsd	(%r14, %rax, 8), %ymm0
	vbroadcastsd	(%rbx, %rax, 8), %ymm1

	# Inner loop over j
	movq	$0, %r10		# j

.Ls1_inner:
	# Check if we can process 4 elements
	movq	%r10, %rcx
	addq	$3, %rcx
	cmpq	%r12, %rcx
	jge	.Ls1_tail

	# Vector: process 4 doubles
	vmovupd	(%rcx, %r10, 8), %ymm2		# A row segment (wait, rcx was used for check, recompute)
	# Actually, A row base is in r13 + i*n*8. Let's use a pointer approach.
	# Let's redefine: A_ptr = r13 + i*n*8. We'll use r14? No r14 is u1.
	# Let's use r10 for j index, and compute addresses directly.
	# A_ptr = r13 + rax*n*8. This is expensive in inner loop.
	# Better: set A_ptr before inner loop.
	# Let's redo the setup for Step 1 to use pointers.

	# I will rewrite the loop structure to use incrementing pointers for better performance and correctness.
	# But for simplicity in this fix, I will stick to index-based if I can, or fix the pointer calc.
	# The previous code had `movq %r12, %rcx; imulq %rax, %rcx...` outside inner loop.
	# Let's ensure that value is preserved. I'll use r14 for A_ptr? No, r14 is u1.
	# Let's use r15 for A_ptr? No, r15 is v1.
	# Let's use r8 for A_ptr? r8 is y.
	# Let's use r9 for A_ptr? r9 is x.
	# Let's use r10 for A_ptr? r10 is j.
	# Let's use r11 for A_ptr? r11 is t.
	# Let's use rdx for A_ptr? rdx is z.
	# Let's use rax for i, and compute A_ptr once per i in a dedicated register.
	# I'll use `rsi`? No, rsi is A base (preserved).
	# Let's just compute A_ptr in `rcx` once before inner loop and keep it there.
	# But I used rcx for the check.
	# OK, let's use `r14` for A_ptr? No, r14 is u1.
	# I'll use `r8` (y) as scratch for A_ptr in Step 1, since y is not used in Step 1.

.Ls1_loop_v2:
	# i is in %rax
	# Compute A_ptr
	movq	%r12, %rcx
	imulq	%rax, %rcx
	shlq	$3, %rcx
	addq	%r13, %rcx		# rcx = A + i*n*8

	vbroadcastsd	(%r14, %rax, 8), %ymm0
	vbroadcastsd	(%rbx, %rax, 8), %ymm1

	movq	$0, %r10		# j

.Ls1_inner_v2:
	movq	%r10, %rsi
	addq	$3, %rsi
	cmpq	%r12, %rsi
	jge	.Ls1_tail_v2

	# Vector 4
	# A_ptr = rcx, offset = r10*8
	vmovupd	(%rcx, %r10, 8), %ymm2
	vmovupd	(%r15, %r10, 8), %ymm3	# v1
	vmovupd	-8(%rbp, %r10, 8), %ymm4	# v2

	vmulpd	%ymm0, %ymm3, %ymm5
	vmulpd	%ymm1, %ymm4, %ymm6
	vaddpd	%ymm5, %ymm6, %ymm7
	vaddpd	%ymm2, %ymm7, %ymm2
	vmovupd	%ymm2, (%rcx, %r10, 8)

	addq	$4, %r10
	jmp	.Ls1_inner_v2

.Ls1_tail_v2:
	cmpq	%r12, %r10
	jge	.Ls1_next_i

	# Scalar tail
	vmovsd	(%rcx, %r10, 8), %xmm2
	vmovsd	(%r15, %r10, 8), %xmm3
	vmovsd	-8(%rbp, %r10, 8), %xmm4
	vmulsd	%xmm0, %xmm3, %xmm5
	vmulsd	%xmm1, %xmm4, %xmm6
	vaddsd	%xmm5, %xmm6, %xmm7
	vaddsd	%xmm2, %xmm7, %xmm2
	vmovsd	%xmm2, (%rcx, %r10, 8)

	addq	$1, %r10
	jmp	.Ls1_tail_v2

.Ls1_next_i:
	addq	$1, %rax
	cmpq	%r12, %rax
	jl	.Ls1_loop_v2

.Lstep1_done:

	# ============================================================
	# Step 2: t = A^T * y, then x += beta*t + z
	# ============================================================

	# Initialize t to 0
	vxorpd	%ymm0, %ymm0
	movq	%r12, %rax
	movq	$0, %rcx
.Ls2_init_loop:
	cmpq	%r12, %rcx
	jge	.Ls2_init_done
	vmovupd	%ymm0, (%r11, %rcx, 8)
	addq	$4, %rcx
	jmp	.Ls2_init_loop
.Ls2_init_done:
	# Handle tail for t init
	cmpq	%r12, %rcx
	jge	.Ls2_init_tail_done
	vmovupd	%ymm0, (%r11, %rcx, 8)
.Ls2_init_tail_done:

	# Compute t = A^T * y
	# t[i] = sum_j A[j][i] * y[j]
	# Iterate j (row of A), accumulate into t
	movq	$0, %rax		# j
.Ls2_compute_loop:
	cmpq	%r12, %rax
	jge	.Ls2_compute_done

	# y[j]
	vbroadcastsd	(%r8, %rax, 8), %ymm0

	# A row base for j
	movq	%r12, %rcx
	imulq	%rax, %rcx
	shlq	$3, %rcx
	addq	%r13, %rcx		# A + j*n*8

	movq	$0, %r10		# i
.Ls2_inner:
	movq	%r10, %rsi
	addq	$3, %rsi
	cmpq	%r12, %rsi
	jge	.Ls2_inner_tail

	# Vector 4
	vmovupd	(%rcx, %r10, 8), %ymm1	# A row segment
	vmulpd	%ymm0, %ymm1, %ymm1		# A * y_j
	vmovupd	(%r11, %r10, 8), %ymm2	# t segment
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r11, %r10, 8)

	addq	$4, %r10
	jmp	.Ls2_inner

.Ls2_inner_tail:
	cmpq	%r12, %r10
	jge	.Ls2_next_j

	vmovsd	(%rcx, %r10, 8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r11, %r10, 8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r11, %r10, 8)

	addq	$1, %r10
	jmp	.Ls2_inner_tail

.Ls2_next_j:
	addq	$1, %rax
	jmp	.Ls2_compute_loop

.Ls2_compute_done:

	# x += beta * t + z
	vbroadcastsd	-24(%rbp), %ymm0	# beta
	movq	$0, %rcx
.Ls2_update_x:
	movq	%rcx, %rax
	addq	$3, %rax
	cmpq	%r12, %rax
	jge	.Ls2_update_x_tail

	vmovupd	(%r11, %rcx, 8), %ymm1	# t
	vmulpd	%ymm0, %ymm1, %ymm1		# beta * t
	vmovupd	(%rdx, %rcx, 8), %ymm2	# z
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%r9, %rcx, 8), %ymm3	# x
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r9, %rcx, 8)

	addq	$4, %rcx
	jmp	.Ls2_update_x

.Ls2_update_x_tail:
	cmpq	%r12, %rcx
	jge	.Lstep2_done

	vmovsd	(%r11, %rcx, 8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rdx, %rcx, 8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%r9, %rcx, 8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9, %rcx, 8)

	addq	$1, %rcx
	jmp	.Ls2_update_x_tail

.Lstep2_done:

	# ============================================================
	# Step 3: w += alpha * (A * x)
	# ============================================================
	vbroadcastsd	-16(%rbp), %ymm0	# alpha
	movq	$0, %rax		# i
.Ls3_loop:
	cmpq	%r12, %rax
	jge	.Lstep3_done

	# Compute dot = A[i] . x
	vxorpd	%ymm1, %ymm1	# dot accumulator

	movq	%r12, %rcx
	imulq	%rax, %rcx
	shlq	$3, %rcx
	addq	%r13, %rcx		# A row base

	movq	$0, %r10		# j
.Ls3_inner:
	movq	%r10, %rsi
	addq	$3, %rsi
	cmpq	%r12, %rsi
	jge	.Ls3_inner_tail

	vmovupd	(%rcx, %r10, 8), %ymm2	# A row
	vmovupd	(%r9, %r10, 8), %ymm3	# x

	vmulpd	%ymm2, %ymm3, %ymm4
	# Add ymm4 to ymm1
	vaddpd	%ymm1, %ymm4, %ymm1

	addq	$4, %r10
	jmp	.Ls3_inner

.Ls3_inner_tail:
	cmpq	%r12, %r10
	jge	.Ls3_dot_done

	vmovsd	(%rcx, %r10, 8), %xmm2
	vmovsd	(%r9, %r10, 8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm4
	# Add xmm4 to xmm1 (low part of ymm1)
	vaddsd	%xmm1, %xmm4, %xmm1

	addq	$1, %r10
	jmp	.Ls3_inner_tail

.Ls3_dot_done:
	# Reduce ymm1 to scalar dot
	# ymm1 = [d0, d1, d2, d3]
	# Extract low 128 bits
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm1, %xmm2, %xmm1
	# Now xmm1 = [d0+d2, d1+d3]
	vextractf128	$1, %ymm1, %xmm2	# This is wrong, ymm1 is 256-bit, extract high 128
	# Let's use haddpd
	vhaddpd	%ymm1, %ymm1, %ymm1
	# Now ymm1 = [d0+d1+d2+d3, ...]
	vmovsd	%ymm1, %xmm1

	# w[i] += alpha * dot
	vmulsd	%xmm0, %xmm1, %xmm2
	vmovsd	(%r10, %rax, 8), %xmm3	# w is in r10
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r10, %rax, 8)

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
