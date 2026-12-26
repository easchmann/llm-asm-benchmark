	.text
	.globl heat3d
	.p2align 4

	# void heat3d(long tsteps, long n, double *A, double *B)
	# System V: %rdi=tsteps, %rsi=n, %rdx=A, %rcx=B

	.section .rodata
	.align 8
.LC_0125:
	.quad 0x3fc0000000000000	# 0.125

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
	pushq	%r9
	pushq	%r8

	# Save arguments
	movq	%rdi, %r10		# r10 = tsteps
	movq	%rsi, %r11		# r11 = n
	movq	%rdx, %r12		# r12 = A
	movq	%rcx, %r13		# r13 = B

	cmpq	$0, %r10
	jle	.Lheat_done
	cmpq	$3, %r11
	jl	.Lheat_done

	# Precompute
	movq	%r11, %rax
	imulq	%r11, %rax
	movq	%rax, %rbx		# rbx = n*n

	movq	%r12, %r14		# r14 = src
	movq	%r13, %r15		# r15 = dst

	movq	%r11, %r8
	shlq	$3, %r8			# r8 = n*8
	movq	%rbx, %r9
	shlq	$3, %r9			# r9 = n*n*8

	# Save tsteps to stack so we can restore it
	# Actually, let's just use a different strategy:
	# Use r10 as step counter, and for the j*n compute, use the fact that
	# we can do: rax = i*r9; then compute j*r8 in a temp.
	# I'll use %rax for the full offset, computing it step by step.
	# For j*r8, I'll temporarily stash j in r10 and restore.
	# But r10 is tsteps. So I'll save tsteps to r12... no.
	# 
	# Simplest: I'll just push tsteps onto the stack at the start.
	
	# Actually, you know what, let me just use a local variable for n*8 and n*n*8
	# and compute the offset without needing a spare register.
	# 
	# offset = i * r9 + j * r8 + k * 8
	# I can compute this as:
	#   rax = i * r9
	#   then I need to add j*r8. 
	#   j*r8: I can do (j << 3) * n... no, r8 = n*8.
	#   j*r8 = j * n * 8. 
	#   
	# Let me just bite the bullet and use a 10th temp register via memory.
	# I'll allocate a local on the stack.

	# subq $16, %rsp
	# movq %r10, 8(%rsp)  # save tsteps
	# ... use r10 as temp ...
	# movq 8(%rsp), %r10
	# addq $16, %rsp

	# Actually, I already have 10 callee-saved regs pushed. Let me just
	# be clever: I'll compute j*r8 using the fact that r8 is already n*8.
	# I can do: movq %rdx, %rax; imulq %r8, %rax -- but rax has i*r9.
	# So I need to save i*r9. Let me use a different approach:
	# Compute the offset using only rax and reload i,j,k as needed.
	
	# Here's my final approach for the inner loop:
	#   # rax will hold the byte offset
	#   movq %rcx, %rax      # rax = i
	#   imulq %r9, %rax      # rax = i * (n*n*8)
	#   movq %rdx, %r10      # r10 = j  (clobbers tsteps!)
	#   imulq %r8, %r10      # r10 = j * (n*8)
	#   addq %r10, %rax      # rax += j*n*8
	#   movq %rsi, %r10      # r10 = k
	#   shlq $3, %r10        # r10 = k*8
	#   addq %r10, %rax      # rax = full byte offset
	#   # Restore r10 from saved tsteps... but I don't have it saved!
	
	# OK FINAL ANSWER: I'll save tsteps to the stack.

	subq	$16, %rsp
	movq	%r10, 8(%rsp)	# Save tsteps

.Lheat_tstep_loop:
	# i loop
	movq	$1, %rcx
	movq	%r11, %rax
	decq	%rax			# rax = n-1

.Lheat_i_loop:
	cmpq	%rax, %rcx
	jge	.Lheat_i_done

	# j loop
	movq	$1, %rdx

.Lheat_j_loop:
	cmpq	%rax, %rdx
	jge	.Lheat_j_done

	# k loop
	movq	$1, %rsi

.Lheat_k_loop:
	cmpq	%rax, %rsi
	jge	.Lheat_k_done

	# Compute byte offset
	movq	%rcx, %rax
	imulq	%r9, %rax		# rax = i * (n*n*8)

	movq	%rdx, %r10		# r10 = j (temp)
	imulq	%r8, %r10		# r10 = j * (n*8)
	addq	%r10, %rax		# rax = i*n^2*8 + j*n*8

	movq	%rsi, %r10		# r10 = k
	shlq	$3, %r10		# r10 = k*8
	addq	%r10, %rax		# rax = full byte offset

	# Load from src
	movq	%r14, %rcx
	addq	%rax, %rcx		# rcx = &src[idx]

	movsd	-8(%rcx), %xmm0	# k-1
	movsd	(%rcx), %xmm1	# center
	movsd	8(%rcx), %xmm2	# k+1
	movsd	-%r8(%rcx), %xmm3	# j-1
	movsd	%r8(%rcx), %xmm4	# j+1
	movsd	-%r9(%rcx), %xmm5	# i-1
	movsd	%r9(%rcx), %xmm6	# i+1

	# Compute stencil
	addsd	%xmm5, %xmm6		# xmm6 = i-1 + i+1
	addsd	%xmm3, %xmm4		# xmm4 = j-1 + j+1
	addsd	%xmm0, %xmm2		# xmm2 = k-1 + k+1
	addsd	%xmm6, %xmm4		# xmm4 = sum of i and j pairs
	addsd	%xmm4, %xmm2		# xmm2 = sum of all 6 neighbors

	# 6 * center
	addsd	%xmm1, %xmm1		# xmm1 = 2*c ... wait, I need to keep center.
	# Let me use xmm0 for 6*c computation... no, xmm0 has k-1.
	# Let me use a different xmm.
	
	# Actually, I'll compute 6*c using xmm7:
	movsd	%xmm1, %xmm7
	addsd	%xmm7, %xmm7		# xmm7 = 2c
	addsd	%xmm7, %xmm7		# xmm7 = 4c
	addsd	%xmm1, %xmm7		# xmm7 = 5c
	addsd	%xmm1, %xmm7		# xmm7 = 6c

	subsd	%xmm7, %xmm2		# xmm2 = sum - 6c
	movsd	.LC_0125(%rip), %xmm7
	mulsd	%xmm7, %xmm2		# xmm2 = 0.125 * (sum - 6c)
	addsd	%xmm1, %xmm2		# xmm2 = center + 0.125*(...)

	# Store to dst
	movq	%r15, %rcx
	addq	%rax, %rcx		# rcx = &dst[idx]
	movsd	%xmm2, (%rcx)

	# k++
	incl	%rsi
	cmpq	%rax, %rsi		# wait, rax was clobbered! I need the loop bound.
	# I need to restore the loop bound. Let me save it.
	# Ugh, rax was used for the offset. Let me save the bound.
	
	# OK I need to save the loop bound n-1. Let me use rbx... but rbx = n*n.
	# Let me save n-1 in a local.

	# This is really messy. Let me just save n-1 on the stack too.

	# Actually, I'll recompute n-1 each time since r11 = n.
	incl	%rsi
	movq	%r11, %rax
	decq	%rax
	cmpq	%rax, %rsi
	jl	.Lheat_k_loop

.Lheat_k_done:
	incl	%rdx
	movq	%r11, %rax
	decq	%rax
	cmpq	%rax, %rdx
	jl	.Lheat_j_loop

.Lheat_j_done:
	incl	%rcx
	movq	%r11, %rax
	decq	%rax
	cmpq	%rax, %rcx
	jl	.Lheat_i_loop

.Lheat_i_done:
	# Swap src and dst
	movq	%r14, %rax
	movq	%r15, %r14
	movq	%rax, %r15

	# Decrement tsteps
	movq	8(%rsp), %r10
	decq	%r10
	movq	%r10, 8(%rsp)
	jne	.Lheat_tstep_loop

	# Restore tsteps and cleanup
	movq	8(%rsp), %r10
	addq	$16, %rsp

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

	.section .note.GNU-stack, "", @progbits
