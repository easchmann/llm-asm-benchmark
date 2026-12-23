	.text
	.globl	trmm
	.type	trmm,@function

trmm:
	# System V x86-64 calling convention:
	# rdi = m
	# rsi = n
	# xmm0 = alpha
	# rdx = A (const double*)
	# rcx = B (double*)

	# Save callee-saved registers we will use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11
	# Save alpha on stack
	subq	$16, %rsp
	movsd	%xmm0, (%rsp)

	# Load arguments into callee-saved registers
	movq	%rdi, %r12		# r12 = m
	movq	%rsi, %r13		# r13 = n
	movq	%rdx, %r14		# r14 = A
	movq	%rcx, %r15		# r15 = B

	# If m == 1, there is nothing to do (no k > i for i=0)
	cmpq	$1, %r12
	je	L_done

	# Precompute strides in bytes
	# A row stride = m * 8
	# B row stride = n * 8
	movq	%r12, %r8
	sall	$3, %r8		# r8 = m*8 (A row stride)
	movq	%r13, %r9
	sall	$3, %r9		# r9 = n*8 (B row stride)

	# Outer loop: i from 0 to m-2
	movq	$0, %rbx		# rbx = i

.L_i_loop:
	# If i >= m-1, done
	movq	%r12, %rax
	decq	%rax
	cmpq	%rbx, %rax
	jge	L_done

	# count = m - 1 - i
	movq	%rax, %rax		# rax = m-1
	subq	%rbx, %rax		# rax = count

	# Compute pointer to A[(i+1)*m + i]
	# offset_index = (i+1)*m + i
	movq	%rbx, %r10
	addq	$1, %r10		# i+1
	imulq	%r12, %r10		# (i+1)*m
	addq	%rbx, %r10		# (i+1)*m + i
	sall	$3, %r10		# byte offset
	lea	%r14(%r10), %r10	# r10 = &A[(i+1)*m + i]

	# Inner loop over columns j
	movq	$0, %r11		# r11 = j

.L_j_loop:
	cmpq	%r13, %r11
	jge	.L_next_i

	# Compute address of B[i][j]
	# index = i*n + j
	movq	%rbx, %r8
	imulq	%r13, %r8		# i*n
	addq	%r11, %r8		# i*n + j
	sall	$3, %r8		# *8
	lea	%r15(%r8), %r8	# r8 = &B[i][j]

	# Load B[i][j]
	movsd	(%r8), %xmm1	# xmm1 = B[i][j]

	# Initialize sum = 0
	vxorps	%xmm2, %xmm2, %xmm2

	# Innermost loop over k = 0 to count-1
	# For each k:
	#   A_val = A[(i+1+k)*m + i]  -> at r10 + k * (m*8)
	#   B_val = B[(i+1+k)*n + j]  -> at B + ((i+1+k)*n + j)*8
	#   sum += A_val * B_val

	movq	$0, %r9		# r9 = k
.L_k_loop:
	cmpq	%rax, %r9
	jge	.L_k_done

	# Load A_val: at r10 + r9 * r8_A_stride where r8_A_stride = m*8
	# We saved A row stride in... let me recompute or save it
	# Actually we overwrote r8. Let me save A row stride differently.
	# Let me use r14 for A base, and compute offset each time.
	
	# A_val address = r10 + r9 * (m*8)
	movq	%r9, %rax2_tmp	# can't, use different reg
	# Let me use %rax for temp
	movq	%r9, %rax
	imulq	%r12, %rax		# r9 * m
	sall	$3, %rax		# *8
	lea	%r10(%rax), %rax	# &A_val
	movsd	(%rax), %xmm3	# xmm3 = A_val

	# B_val address = r15 + ((i+1+k)*n + j)*8
	movq	%rbx, %rax		# i
	addq	$1, %rax		# i+1
	addq	%r9, %rax		# i+1+k
	imulq	%r13, %rax		# *n
	addq	%r11, %rax		# + j
	sall	$3, %rax		# *8
	lea	%r15(%rax), %rax	# &B_val
	movsd	(%rax), %xmm4	# xmm4 = B_val

	# sum += A_val * B_val
	mulsd	%xmm4, %xmm3
	addsd	%xmm3, %xmm2

	addq	$1, %r9
	jmp	.L_k_loop

.L_k_done:
	# xmm2 = sum
	# Load alpha
	movsd	(%rsp), %xmm5
	mulsd	%xmm2, %xmm5	# xmm5 = alpha * sum
	addsd	%xmm5, %xmm1	# xmm1 = B[i][j] + alpha * sum

	# Store back to B[i][j]
	# Recompute address of B[i][j]
	movq	%rbx, %rax
	imulq	%r13, %rax
	addq	%r11, %rax
	sall	$3, %rax
	lea	%r15(%rax), %rax
	movsd	%xmm1, (%rax)

	# Next j
	addq	$1, %r11
	jmp	.L_j_loop

.L_next_i:
	addq	$1, %rbx
	jmp	.L_i_loop

L_done:
	# Restore stack
	addq	$16, %rsp
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	trmm, .-trmm
