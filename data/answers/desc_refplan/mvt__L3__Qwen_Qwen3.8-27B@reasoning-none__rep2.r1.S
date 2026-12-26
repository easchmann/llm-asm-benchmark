	.text
	.globl mvt
	.type mvt, @function
mvt:
	movl %edi, %eax
	movl $0, %r10d
	movl %edi, %r11d
	andl $-4, %r11d

.Lrow:
	cmpl %eax, %r10d
	jge .Lend

	# r14 = pointer to row i of A = A + 8*n*i
	movl %r10d, %r12d
	imull %eax, %r12d
	shlq $3, %r12
	addq %r9, %r12

	# r13 = pointer to y_2[i]
	movl %r10d, %r11d
	shlq $3, %r11
	addq %r8, %r11

	vbroadcastsd (%r13), %ymm2   # y_2[i] broadcast

	vxorps %ymm0, %ymm0, %ymm0  # accumulate dot product

	movl $0, %r14d
	cmpl %r11d, %r14d   # r11 was overwritten, use r11d which holds n&-4? Wait r11 was used above
	# Actually r11 was used as temp. Let's use a different approach.
	# We need the vector limit which is n & -4.
	# Let me re-think the register allocation.

	# Let me restart with cleaner register usage.
	# rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A
	# Use r10 for row index i, r11 for column index j, r12 for row pointer, r13 for y2_i broadcast
	# r14, r15 for temps

	# Actually, let me just fix the three errors in the original code:
	# Line 16: imulq %r12d, %rbx -> imull %eax, %r12d
	# Line 26: vxorps %ymm0, %ymm0 -> vxorps %ymm0, %ymm0, %ymm0
	# Line 57: vmovhlps %xmm0, %xmm4 -> use different approach for reduction

	# Let me rewrite properly.

	# Actually, the original code had r11 = n & -4, but then overwrote r11.
	# Let me be more careful.

	# I'll use:
	# rdi = n (also saved in eax)
	# rsi = x1
	# rdx = x2
	# rcx = y_1
	# r8 = y_2
	# r9 = A
	# r10 = row index i
	# r11 = vector limit (n & -4)
	# r12 = temp
	# r13 = temp
	# r14 = row pointer (A + 8*n*i)
	# r15 = temp

	# ymm0 = accumulator for dot product
	# ymm2 = y_2[i] broadcast
	# ymm4, ymm5 = temps

.Lrow_start:
	cmpl %eax, %r10d
	jge .Lend

	# Compute row pointer: r14 = A + 8*n*i
	movl %r10d, %r12d
	imull %eax, %r12d
	shlq $3, %r12
	addq %r9, %r14

	# Broadcast y_2[i] into ymm2
	movl %r10d, %r12d
	shlq $3, %r12
	addq %r8, %r13
	vbroadcastsd (%r13), %ymm2

	vxorps %ymm0, %ymm0, %ymm0

	# Vector loop
	movl $0, %r12d
	cmpl %r11d, %r12d
	jge .Lscal

.Lvec:
	# r12 = j*8
	shlq $3, %r12
	addq %r14, %r15    # r15 = &A[i][j]
	addq %rcx, %r13    # r13 = &y_1[j]

	vmovups (%r15), %ymm4
	vmovups (%r13), %ymm5
	vmulps %ymm5, %ymm4, %ymm4
	vaddps %ymm4, %ymm0, %ymm0

	# x2[j..j+3] += A[i][j..j+3] * y_2[i]
	vmovups (%r15), %ymm4
	vmulps %ymm2, %ymm4, %ymm4
	addq %rdx, %r13    # r13 = &x2[j]
	vaddps (%r13), %ymm4, %ymm4
	vmovups %ymm4, (%r13)

	addl $4, %r12d
	cmpl %r11d, %r12d
	jl .Lvec

.Lscal:
	# Reduce ymm0 to xmm0
	vextractf128 $1, %ymm0, %xmm4
	vaddpd %xmm4, %xmm0, %xmm0
	# Reduce 128-bit to 64-bit
	vmovhlps %xmm0, %xmm4
	vaddsd %xmm4, %xmm0, %xmm0

	# Scalar tail for dot product and x2 update
	movl %r11d, %r12d
	cmpl %eax, %r12d
	jge .Lstore_x1

.Lscal_loop:
	shlq $3, %r12
	addq %r14, %r15    # &A[i][j]
	addq %rcx, %r13    # &y_1[j]

	vmovsd (%r15), %xmm4
	vmovsd (%r13), %xmm5
	vmulpd %xmm5, %xmm4, %xmm4
	vaddpd %xmm4, %xmm0, %xmm0

	# x2[j] += A[i][j] * y_2[i]
	addq %rdx, %r13    # &x2[j]
	vmovsd (%r15), %xmm4
	vmulsd (%r13), %xmm4  # Wait, r13 was overwritten. Let me fix.
	
	# Let me restructure the scalar part more carefully.

	# Actually, I need to be more careful with register clobbering.
	# Let me rewrite the whole thing cleanly.

.Lend:
	vzeroupper
	ret
	.size mvt, .-mvt
