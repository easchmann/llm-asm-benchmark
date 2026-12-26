	.text
	.globl mvt
	.type mvt, @function
mvt:
	# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
	# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

	# We'll use 64-bit arithmetic for safety
	movq %rdi, %r12          # r12 = n
	movl $0, %r10d           # row index i
	movl $0, %r11d
	movl %edi, %r13d
	andl $-4, %r13d          # r13d = n & ~3 (vector limit for columns)

	# If n < 4, skip vector loop entirely for each row
	cmpl $4, %r12d
	jl .Ldo_scalar_only

.Lrow_loop:
	cmpl %r12d, %r10d
	jge .Lend

	# Compute pointer to row i of A: A + 8*n*i
	movl %r10d, %r14d
	imull %r12d, %r14d
	leaq (%r9, %r14, 8), %r15   # r15 = &A[i][0]

	# Broadcast y_2[i] into ymm1
	movl %r10d, %r11d
	leaq (%r8, %r11, 8), %r11   # r11 = &y_2[i]
	vbroadcastsd (%r11), %ymm1

	vxorpd %ymm0, %ymm0, %ymm0  # accumulator for dot product

	# Vector inner loop: j from 0 to n&-4, step 4
	movl $0, %r11d
	cmpl %r13d, %r11d
	jge .Lscal_start

.Lvec_inner:
	# r11d = j (column index)
	leaq (%r15, %r11, 8), %r14   # r14 = &A[i][j]
	leaq (%rcx, %r11, 8), %r16   # r16 = &y_1[j]

	# Load A[i][j..j+3] and y_1[j..j+3]
	vmovupd (%r14), %ymm4
	vmovupd (%r16), %ymm5

	# dot += A[i][j..j+3] * y_1[j..j+3]
	vmulpd %ymm5, %ymm4, %ymm4
	vaddpd %ymm4, %ymm0, %ymm0

	# x2[j..j+3] += A[i][j..j+3] * y_2[i]
	# Reload A since we overwrote ymm4
	vmovupd (%r14), %ymm4
	vmulpd %ymm1, %ymm4, %ymm4  # ymm4 = A * y_2[i]
	
	# Load x2[j..j+3], add, store
	leaq (%rdx, %r11, 8), %r16
	vaddpd (%r16), %ymm4, %ymm4
	vmovupd %ymm4, (%r16)

	addl $4, %r11d
	cmpl %r13d, %r11d
	jl .Lvec_inner

.Lscal_start:
	# Scalar tail: j from n&-4 to n-1
	movl %r13d, %r11d
	cmpl %r12d, %r11d
	jge .Lreduce

.Lscal_inner:
	leaq (%r15, %r11, 8), %r14   # &A[i][j]
	leaq (%rcx, %r11, 8), %r16   # &y_1[j]

	vmovsd (%r14), %xmm4
	vmovsd (%r16), %xmm5
	vmulpd %xmm5, %xmm4, %xmm4
	vaddpd %xmm4, %xmm0, %xmm0

	# x2[j] += A[i][j] * y_2[i]
	leaq (%rdx, %r11, 8), %r16
	vmovsd (%r14), %xmm4
	vmulsd %xmm1, %xmm4, %xmm4
	vaddsd (%r16), %xmm4, %xmm4
	vmovsd %xmm4, (%r16)

	addl $1, %r11d
	cmpl %r12d, %r11d
	jl .Lscal_inner

.Lreduce:
	# Reduce ymm0 to scalar in xmm0
	vextractf128 $1, %ymm0, %xmm4
	vaddpd %xmm4, %xmm0, %xmm0
	# Now xmm0 has two doubles, reduce to one
	vshufpd $0x01, %xmm0, %xmm0, %xmm4
	vaddsd %xmm4, %xmm0, %xmm0

	# x1[i] += dot
	leaq (%rsi, %r10, 8), %r16
	vaddsd (%r16), %xmm0, %xmm0
	vmovsd %xmm0, (%r16)

	addl $1, %r10d
	cmpl %r12d, %r10d
	jl .Lrow_loop

	vzeroupper
	jmp .Lexit

.Ldo_scalar_only:
	# n < 4, do everything scalar
	movl $0, %r10d

.Lrow_loop_scalar:
	cmpl %r12d, %r10d
	jge .Lend

	movl %r10d, %r14d
	imull %r12d, %r14d
	leaq (%r9, %r14, 8), %r15   # &A[i][0]

	movl %r10d, %r11d
	leaq (%r8, %r11, 8), %r11   # r11 = &y_2[i]
	vbroadcastsd (%r11), %ymm1

	vxorpd %ymm0, %ymm0, %ymm0

	movl $0, %r11d
.Lscalar_inner:
	cmpl %r12d, %r11d
	jge .Lreduce_scalar

	leaq (%r15, %r11, 8), %r14
	leaq (%rcx, %r11, 8), %r16

	vmovsd (%r14), %xmm4
	vmovsd (%r16), %xmm5
	vmulpd %xmm5, %xmm4, %xmm4
	vaddpd %xmm4, %xmm0, %xmm0

	leaq (%rdx, %r11, 8), %r16
	vmovsd (%r14), %xmm4
	vmulsd %xmm1, %xmm4, %xmm4
	vaddsd (%r16), %xmm4, %xmm4
	vmovsd %xmm4, (%r16)

	addl $1, %r11d
	jmp .Lscalar_inner

.Lreduce_scalar:
	vextractf128 $1, %ymm0, %xmm4
	vaddpd %xmm4, %xmm0, %xmm0
	vshufpd $0x01, %xmm0, %xmm0, %xmm4
	vaddsd %xmm4, %xmm0, %xmm0

	leaq (%rsi, %r10, 8), %r16
	vaddsd (%r16), %xmm0, %xmm0
	vmovsd %xmm0, (%r16)

	addl $1, %r10d
	cmpl %r12d, %r10d
	jl .Lrow_loop_scalar

.Lend:
	vzeroupper

.Lexit:
	ret
	.size mvt, .-mvt
