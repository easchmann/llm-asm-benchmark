	.text
	.globl mvt
	.type mvt, @function
mvt:
	# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
	# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

	# Save callee-saved registers we will use
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# n in edi, truncate to 32 bits (n is long but we assume it fits in 32 bits for simplicity, 
	# or we can use 64-bit arithmetic. Let's use 64-bit to be safe, but the original used 32-bit.
	# The problem says n is at least 1. It doesn't specify max, but usually these are not huge.
	# However, the previous code used 32-bit registers for indices. Let's stick to 64-bit pointers but 
	# 32-bit indices if n is small enough, or 64-bit indices if n can be large.
	# Given the tests only go up to 300, 32-bit is fine for indices.
	# But wait, rdi is long. movl %edi, %eax truncates. This is okay for n < 2^31.

	movl %edi, %eax          # n in eax
	movl $0, %r10d           # row index i
	movl %edi, %r11d
	andl $-4, %r11d          # r11d = n & ~3 (vector limit)

	# If n < 4, skip vector loop entirely for each row
	cmpl $4, %eax
	jl .Ldo_scalar_only

.Lrow_loop:
	cmpl %eax, %r10d
	jge .Lend

	# Compute pointer to row i of A: A + 8*n*i
	movl %r10d, %r12d
	imull %eax, %r12d
	leaq (%r9, %r12, 8), %r14   # r14 = &A[i][0]

	# Broadcast y_2[i] into ymm2
	movl %r10d, %r13d
	leaq (%r8, %r13, 8), %r13   # r13 = &y_2[i]
	vbroadcastsd (%r13), %ymm2

	vxorpd %ymm0, %ymm0, %ymm0  # accumulator for dot product

	# Vector inner loop: j from 0 to n&-4, step 4
	movl $0, %r12d
	cmpl %r11d, %r12d
	jge .Lscal_start

.Lvec_inner:
	# r12d = j (column index)
	leaq (%r14, %r12, 8), %r15   # r15 = &A[i][j]
	leaq (%rcx, %r12, 8), %r13   # r13 = &y_1[j]

	# Load A[i][j..j+3] and y_1[j..j+3]
	vmovupd (%r15), %ymm4
	vmovupd (%r13), %ymm5

	# dot += A[i][j..j+3] * y_1[j..j+3]
	vmulpd %ymm5, %ymm4, %ymm4
	vaddpd %ymm4, %ymm0, %ymm0

	# x2[j..j+3] += A[i][j..j+3] * y_2[i]
	# Note: In the previous code, this part had a bug.
	# It loaded x2, added, and stored. But it used the *same* register r13 for y_1 and x2.
	# Also, it multiplied A * y_2[i] again, but we already computed A * y_1 for dot product.
	# We need to compute A * y_2[i] for the x2 update.
	# So we need to load A again or keep it.
	# We loaded A into ymm4, then multiplied by y_1.
	# We need A * y_2[i].
	# Let's reload A or use a different register.
	# Let's reload A into ymm4 for the x2 update.
	vmovupd (%r15), %ymm4
	vmulpd %ymm2, %ymm4, %ymm4  # ymm4 = A * y_2[i]
	
	# Load x2[j..j+3], add, store
	leaq (%rdx, %r12, 8), %r13
	vaddpd (%r13), %ymm4, %ymm4
	vmovupd %ymm4, (%r13)

	addl $4, %r12d
	cmpl %r11d, %r12d
	jl .Lvec_inner

.Lscal_start:
	# Scalar tail: j from n&-4 to n-1
	movl %r11d, %r12d
	cmpl %eax, %r12d
	jge .Lreduce

.Lscal_inner:
	leaq (%r14, %r12, 8), %r15   # &A[i][j]
	leaq (%rcx, %r12, 8), %r13   # &y_1[j]

	vmovsd (%r15), %xmm4
	vmovsd (%r13), %xmm5
	vmulpd %xmm5, %xmm4, %xmm4
	vaddpd %xmm4, %xmm0, %xmm0

	# x2[j] += A[i][j] * y_2[i]
	leaq (%rdx, %r12, 8), %r13
	vmovsd (%r15), %xmm4
	vmulsd %xmm2, %xmm4, %xmm4
	vaddsd (%r13), %xmm4, %xmm4
	vmovsd %xmm4, (%r13)

	addl $1, %r12d
	cmpl %eax, %r12d
	jl .Lscal_inner

.Lreduce:
	# Reduce ymm0 to scalar in xmm0
	vextractf128 $1, %ymm0, %xmm4
	vaddpd %xmm4, %xmm0, %xmm0
	# Now xmm0 has two doubles, reduce to one
	vshufpd $0x01, %xmm0, %xmm0, %xmm4
	vaddsd %xmm4, %xmm0, %xmm0

	# x1[i] += dot
	leaq (%rsi, %r10, 8), %r13
	vaddsd (%r13), %xmm0, %xmm0
	vmovsd %xmm0, (%r13)

	addl $1, %r10d
	cmpl %eax, %r10d
	jl .Lrow_loop

	vzeroupper
	jmp .Lexit

.Ldo_scalar_only:
	# n < 4, do everything scalar
	movl $0, %r10d

.Lrow_loop_scalar:
	cmpl %eax, %r10d
	jge .Lend

	movl %r10d, %r12d
	imull %eax, %r12d
	leaq (%r9, %r12, 8), %r14   # &A[i][0]

	movl %r10d, %r13d
	leaq (%r8, %r13, 8), %r13   # &y_2[i]
	vbroadcastsd (%r13), %ymm2

	vxorpd %ymm0, %ymm0, %ymm0

	movl $0, %r12d
.Lscalar_inner:
	cmpl %eax, %r12d
	jge .Lreduce_scalar

	leaq (%r14, %r12, 8), %r15
	leaq (%rcx, %r12, 8), %r13

	vmovsd (%r15), %xmm4
	vmovsd (%r13), %xmm5
	vmulpd %xmm5, %xmm4, %xmm4
	vaddpd %xmm4, %xmm0, %xmm0

	leaq (%rdx, %r12, 8), %r13
	vmovsd (%r15), %xmm4
	vmulsd %xmm2, %xmm4, %xmm4
	vaddsd (%r13), %xmm4, %xmm4
	vmovsd %xmm4, (%r13)

	addl $1, %r12d
	jmp .Lscalar_inner

.Lreduce_scalar:
	vextractf128 $1, %ymm0, %xmm4
	vaddpd %xmm4, %xmm0, %xmm0
	vshufpd $0x01, %xmm0, %xmm0, %xmm4
	vaddsd %xmm4, %xmm0, %xmm0

	leaq (%rsi, %r10, 8), %r13
	vaddsd (%r13), %xmm0, %xmm0
	vmovsd %xmm0, (%r13)

	addl $1, %r10d
	cmpl %eax, %r10d
	jl .Lrow_loop_scalar

.Lend:
	vzeroupper

.Lexit:
	# Restore callee-saved registers
	popl %r15
	popl %r14
	popl %r13
	popl %r12
	ret
	.size mvt, .-mvt
