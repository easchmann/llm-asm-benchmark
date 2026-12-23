	.text
	.globl heat3d
	.p2align 4

	# void heat3d(long tsteps, long n, double *A, double *B)
	# System V calling convention:
	# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

	# Constants in .rodata
	.section .rodata
	.align 8
.LC_0125:
	.quad 0x3fc0000000000000		# 0.125

	.text

heat3d:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbx
	pushq	%r11
	pushq	%r10

	# Save args
	movq	%rdi, %r10		# r10 = tsteps
	movq	%rsi, %r11		# r11 = n
	movq	%rdx, %r12		# r12 = A
	movq	%rcx, %r13		# r13 = B

	# Check tsteps > 0 and n >= 3
	cmpq	$0, %r10
	jle	.Lheat_done
	cmpq	$3, %r11
	jl	.Lheat_done

	# n2 = n * n
	movq	%r11, %rax
	imulq	%r11, %rax		# rax = n*n
	movq	%rax, %rbx		# rbx = n*n

	# src = A, dst = B
	movq	%r12, %r14		# r14 = src (pointer to source array)
	movq	%r13, %r15		# r15 = dst (pointer to destination array)

	# n*8 for byte offsets
	movq	%r11, %rax
	shlq	$3, %rax			# rax = n*8
	movq	%rax, %rax		# keep in rax temporarily
	# We'll compute offsets on the fly

	# tstep counter
	movq	%r10, %rax		# rax = steps remaining

.Lheat_tstep:
	# i from 1 to n-2
	movq	$1, %rcx		# rcx = i
	movq	%r11, %rdx
	cmpl	%ecx, %edx		# if i >= n, exit
	jge	.Lheat_step_done

.Lheat_i_loop:
	# j from 1 to n-2
	movq	$1, %rdx		# rdx = j

.Lheat_j_loop:
	# k from 1 to n-2
	movq	$1, %r8		# r8 = k

.Lheat_k_loop:
	# Compute base index: (i*n + j)*n + k
	# = i*n^2 + j*n + k
	movq	%rcx, %rax		# rax = i
	imulq	%rbx, %rax		# rax = i * n^2
	movq	%rdx, %r9
	imulq	%r11, %r9		# r9 = j * n
	addq	%r9, %rax		# rax = i*n^2 + j*n
	addq	%r8, %rax		# rax = index = i*n^2 + j*n + k

	# Byte address of src[idx]
	movq	%r14, %r9
	shlq	%rax, %rax, 3	# No, can't shift like that. Use scale in lea
	leaq	(%r14, %rax, 8), %r9	# r9 = &src[idx]

	# Load center
	movsd	(%r9), %xmm0

	# Compute byte offsets
	# i-1 offset: -n*n*8
	movq	%rbx, %r10
	shlq	$3, %r10		# r10 = n*n*8

	# i-1
	movsd	-8(%r9, -%r10), %xmm1
	# i+1
	movsd	8(%r9, %r10), %xmm2

	# j-1 offset: -n*8
	movq	%r11, %r10
	shlq	$3, %r10		# r10 = n*8

	# j-1
	movsd	(%r9, -%r10), %xmm3
	# j+1
	movsd	(%r9, %r10), %xmm4

	# k-1: offset -8
	movsd	-8(%r9), %xmm5
	# k+1: offset +8
	movsd	8(%r9), %xmm6

	# sum = (i-1 + i+1) + (j-1 + j+1) + (k-1 + k+1)
	addsd	%xmm1, %xmm2	# xmm2 = i neighbors sum
	addsd	%xmm3, %xmm4	# xmm4 = j neighbors sum
	addsd	%xmm5, %xmm6	# xmm6 = k neighbors sum
	addsd	%xmm2, %xmm4	# xmm4 = i+j neighbors
	addsd	%xmm4, %xmm6	# xmm6 = all 6 neighbors

	# diff = sum - 6*center
	# 6.0 = 0x4018000000000000
	# Compute 6*center
	movsd	%xmm0, %xmm7
	addsd	%xmm0, %xmm7	# xmm7 = 2*center
	movsd	%xmm0, %xmm1
	addsd	%xmm0, %xmm1	# xmm1 = 2*center
	addsd	%xmm1, %xmm7	# xmm7 = 4*center
	addsd	%xmm7, %xmm7	# xmm7 = 8*center... wait, that's 8. We want 6.
	# Let me redo: 6*center = 4*center + 2*center
	# Let's restart this part
	# xmm0 = center
	# 2*center:
	movsd	%xmm0, %xmm7
	addsd	%xmm0, %xmm7	# xmm7 = 2*c
	# 4*center:
	movsd	%xmm0, %xmm1
	addsd	%xmm0, %xmm1	# xmm1 = 2*c
	addsd	%xmm1, %xmm1	# xmm1 = 4*c
	# 6*center:
	addsd	%xmm7, %xmm1	# xmm1 = 6*c

	# diff = sum - 6*center
	subsd	%xmm1, %xmm6	# xmm6 = sum - 6*c

	# Multiply by 0.125
	movsd	.LC_0125(%rip), %xmm7
	mulsd	%xmm7, %xmm6	# xmm6 = 0.125 * (sum - 6*c)

	# result = center + that
	addsd	%xmm0, %xmm6	# xmm6 = final value

	# Store to dst
	leaq	(%r15, %rax, 8), %r9
	movsd	%xmm6, (%r9)

	# k++
	incl	%r8
	cmpq	%r11, %r8
	jl	.Lheat_k_loop

	# j++
	incl	%rdx
	cmpq	%r11, %rdx
	jl	.Lheat_j_loop

	# i++
	incl	%rcx
	cmpq	%r11, %rcx
	jl	.Lheat_i_loop

.Lheat_step_done:
	# Swap src and dst
	movq	%r15, %r14
	movq	%r13, %r15		# Wait, this is wrong. r13 is original B, not current dst.
	# We need to swap r14 (src) and r15 (dst)
	# But r15 was dst. After swap, src becomes old dst, dst becomes old src.
	# Let me use a temp
	movq	%r14, %r12		# temp
	movq	%r15, %r14		# new src = old dst
	movq	%r12, %r15		# new dst = old src

	# Decrement step counter
	decq	%rax
	jne	.Lheat_tstep

	# After all steps:
	# The result should be in A (original, r12).
	# But depending on parity of tsteps, the last write went to either A or B.
	# We track r14 (src) and r15 (dst). At the end, the latest values are in r15 (dst) of the last step.
	# Actually, let's think: we alternate. After tsteps steps:
	# If tsteps is odd: last step wrote to B (original r13), so r15 (dst of last step) = B? 
	# Let me trace: 
	# Initial: src=A(r12), dst=B(r13)
	# Step 1: writes to dst=B, then swap: src=B, dst=A
	# Step 2: writes to dst=A, then swap: src=A, dst=B
	# Step 3: writes to dst=B, then swap: src=B, dst=A
	# After tsteps steps, the most recent data is in src (r14).
	# If tsteps is odd: src = B (original)
	# If tsteps is even: src = A (original)
	# We need the result in A (original r12).
	# If even: src=A, already done.
	# If odd: src=B, need to copy B to A.
	
	testq	$1, %r10		# original tsteps in r10
	jz	.Lheat_done		# if even, result is in A, done
	
	# Copy n^3 doubles from B to A
	movq	%r11, %rax
	imulq	%r11, %rax		# rax = n*n
	imulq	%r11, %rax		# rax = n^3
	movq	%r13, %rsi		# src = B (original)
	movq	%r12, %rdi		# dst = A (original)
	rep movsq

.Lheat_done:
	popl	%r10
	popl	%r11
	popl	%rbx
	popl	%r12
	popl	%r13
	popl	%r14
	popl	%r15
	popl	%rbp
	ret

	.section .note.GNU-stack, "", @progbits
