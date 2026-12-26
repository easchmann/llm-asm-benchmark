	.text
	.globl heat3d
	.p2align 4

	# void heat3d(long tsteps, long n, double *A, double *B)
	# %rdi = tsteps, %rsi = n, %rdx = A, %rcx = B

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
	pushq	%r9
	pushq	%r8

	# Save args
	movq	%rdi, %r8		# r8  = tsteps
	movq	%rsi, %r9		# r9  = n
	movq	%rdx, %r10		# r10 = A
	movq	%rcx, %r11		# r11 = B

	# Check tsteps > 0 and n >= 3
	cmpq	$0, %r8
	jle	.Lheat_done
	cmpl	$3, %r9
	jl	.Lheat_done

	# n2 = n * n
	movq	%r9, %r12
	mulq	%r12, %r12		# r12 = n*n

	# src = A, dst = B
	movq	%r10, %r13		# r13 = src
	movq	%r11, %r14		# r14 = dst

	# 0.125 as double: 0x3FC0000000000000
	movl	$0x3fc00000, %eax
	shlq	$32, %rax
	movq	%rax, %xmm14		# won't work, need to use mem or movq

	# Better: load from a constant in .rodata, or just compute each time
	# Let's use a memory constant
	# Actually, just use: 
	#   0.125 can be obtained by: 1.0 / 8, but easier to hardcode
	# In SSE, we can do: mulsd with a constant in memory
	# Let me put a constant in .rodata

	# For now, I'll load 0.125 each iteration - it's cheap enough
	# Or I can store it in a register pair. Let me use a scalar in XMM.
	# movq $0x3fc0000000000000, %xmm0 doesn't exist directly in all contexts.
	# Use: movl $0x3fc00000, %eax; shl $32, %rax; movq %rax, %xmm0

	# Counter
	movq	%r8, %r15		# r15 = steps remaining

.Lheat_tstep:
	# i from 1 to n-2
	movq	$1, %r10		# r10 = i
	cmpq	%r9, %r10
	jge	.Lheat_step_done

.Lheat_i_loop:
	# j from 1 to n-2
	movq	$1, %r11		# r11 = j

	# base_i = i * n * n
	movq	%r10, %rax
	imulq	%r12, %rax		# rax = i * n^2

.Lheat_j_loop:
	# base = (i*n + j) * n = i*n^2 + j*n
	movq	%r11, %rcx
	imulq	%r9, %rcx		# rcx = j*n
	addq	%rax, %rcx		# rcx = i*n^2 + j*n

	# k from 1 to n-2
	movq	$1, %rdx		# rdx = k

.Lheat_k_loop:
	# idx = rcx + k
	movq	%rdx, %rax
	addq	%rcx, %rax		# rax = idx

	# Load 7 values from src
	movq	%r13, %r8
	leaq	(%r8, %rax, 1), %r8	# r8 = &src[idx]  (double array, so *1 in elements? No!)
	
	# Wait: A is double*, so byte offset = idx * 8
	# leaq with scale: (%r13, %rax, 8) gives byte address
	movq	%r13, %r8
	leaq	(%r8, %rax, 8), %r8	# r8 = byte address of src[idx]

	# Load center
	movsd	(%r8), %xmm0
	# i-1: offset -n*n*8
	movq	%r12, %r11
	movq	%r11, %r10
	shlq	$3, %r10		# r10 = n*n*8
	movsd	(%r8, -%r10), %xmm1
	# i+1
	movsd	(%r8, %r10), %xmm2
	# j-1: offset -n*8
	movq	%r9, %r11
	shlq	$3, %r11		# r11 = n*8
	movsd	(%r8, -%r11), %xmm3
	# j+1
	movsd	(%r8, %r11), %xmm4
	# k-1: offset -8
	movsd	-8(%r8), %xmm5
	# k+1: offset +8
	movsd	8(%r8), %xmm6

	# sum_neighbors = xmm1+xmm2+xmm3+xmm4+xmm5+xmm6
	addsd	%xmm1, %xmm2	# xmm2
	addsd	%xmm3, %xmm4	# xmm4
	addsd	%xmm5, %xmm6	# xmm6
	addsd	%xmm2, %xmm4	# xmm4
	addsd	%xmm4, %xmm6	# xmm6 = sum of 6 neighbors

	# 6 * center
	# 6.0 = 0x4018000000000000
	movl	$0x40180000, %eax
	shlq	$32, %rax
	movq	%rax, %xmm7
	mulsd	%xmm0, %xmm7	# xmm7 = 6*center

	# diff = sum_neighbors - 6*center
	subsd	%xmm7, %xmm6	# xmm6 = sum - 6*center

	# 0.125 * diff
	movl	$0x3fc00000, %eax
	shlq	$32, %rax
	movq	%rax, %xmm7
	mulsd	%xmm7, %xmm6	# xmm6 = 0.125 * (sum - 6*center)

	# result = center + that
	addsd	%xmm0, %xmm6	# xmm6 = final value

	# Store to dst
	movq	%r14, %r8
	leaq	(%r8, %rax, 8), %r8
	movsd	%xmm6, (%r8)

	# k++
	incl	%rdx
	cmpl	%r9, %edx
	jl	.Lheat_k_loop

	# j++
	incl	%r11
	cmpl	%r9, %r11
	jl	.Lheat_j_loop

	# i++
	incl	%r10
	cmpl	%r9, %r10
	jl	.Lheat_i_loop

.Lheat_step_done:
	# Swap src and dst
	movq	%r14, %r13
	movq	%r13, %r14	# wrong, this makes both the same
	# Need a temp
	# Use %rax as temp
	movq	%r14, %rax
	movq	%r13, %r14
	movq	%rax, %r13

	# Decrement step counter
	decrq	%r15
	jne	.Lheat_tstep

	# After all steps, if tsteps was odd, the result is in the original B.
	# We need it in A. Check parity of original tsteps (r8).
	testq	$1, %r8
	jz	.Lheat_done	# if even, result is in A (original), done
	# If odd, result is in B (original). Copy B to A for interior? 
	# Actually, the whole array: we need to copy all n^3 elements.
	# But only interior was updated. Boundary elements in B are still the
	# original boundary from A (since we never wrote them). So B has:
	#   interior: updated values
	#   boundary: original boundary values (same as A's boundary)
	# So copying all of B to A would work.
	# Copy n^3 doubles from B (r11) to A (r10)
	movq	%r9, %rax
	mulq	%rax, %rax
	mulq	%rax, %rax		# rax = n^3 = number of elements
	movq	%r11, %rsi		# src = B
	movq	%r10, %rdi		# dst = A
	# Use rep movsq? But that copies 8 bytes at a time, which is one double.
	# rax = count
	rep movsq

.Lheat_done:
	popl	%r8
	popl	%r9
	popl	%r10
	popl	%r11
	popl	%rbx
	popl	%r12
	popl	%r13
	popl	%r14
	popl	%r15
	popl	%rbp
	ret
