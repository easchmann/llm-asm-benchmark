	.text
	.globl mvt
	.type mvt, @function
mvt:
	# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
	# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

	movq  %rdi, %r10            # i = 0 (row index)
	xorq  %r10, %r10

	# r12 = n & -4 (number of columns for vector part)
	leaq  -4(%rdi), %r12
	andq  %rdi, %r12

	movq  %r9, %rax             # rax = pointer to current row of A
	movq  %rdi, %r13            # r13 = n

.row_loop:
	cmpq  %r13, %r10
	jge   .end_outer

	# Initialize accumulator
	vxorps %ymm2, %ymm2, %ymm2

	# Load and broadcast y_2[i]
	movsd  (%r8, %r10, 8), %xmm3
	vbroadcastsd %xmm3, %ymm3

	# Set up pointers for vector loop
	movq  %rcx, %r14            # y_1 pointer
	movq  %rdx, %r15            # x2 pointer
	movq  %rax, %r16            # A row pointer
	movq  %r12, %r11            # remaining vector columns

.vec_loop:
	cmpq  $0, %r11
	jle   .vec_done

	# Load 4 doubles from A[i][j..j+3]
	vmovupd (%r16), %ymm0

	# Load 4 doubles from y_1[j..j+3]
	vmovupd (%r14), %ymm1

	# Accumulate dot product: ymm2 += A_row * y_1
	vmulps %ymm1, %ymm0, %ymm0
	vaddps %ymm0, %ymm2, %ymm2

	# x2[j..j+3] += A_row * y_2[i]
	vmulps %ymm3, %ymm0, %ymm0
	vmovupd (%r15), %ymm1
	vaddps %ymm0, %ymm1, %ymm1
	vmovupd %ymm1, (%r15)

	# Advance pointers
	addq  $32, %r14
	addq  $32, %r15
	addq  $32, %r16
	subq  $4, %r11

	jmp   .vec_loop

.vec_done:
	# Reduce ymm2 to scalar
	# ymm2 = [d0, d1, d2, d3]
	vextractf128 $1, %ymm2, %xmm0
	vextractf128 $0, %ymm2, %xmm1
	vaddpd   %xmm0, %xmm1, %xmm1   # xmm1 = [d0+d2, d1+d3]
	# Add the two doubles in xmm1
	# Use vshufpd to swap: xmm0 = [d1+d3, d0+d2]
	vshufpd $1, %xmm1, %xmm1, %xmm0
	vaddsd   %xmm0, %xmm1, %xmm1   # xmm1[0] = (d0+d2) + (d1+d3)

	# Scalar tail: j from r12 to n-1
	movq  %r12, %r11
	cmpq  %r13, %r11
	jge   .tail_done

.tail_loop:
	cmpq  %r13, %r11
	jge   .tail_done

	# Load A[i][j]
	movsd  (%r16), %xmm0
	# Load y_1[j]
	movsd  (%r14), %xmm1
	# Multiply and add to accumulator
	vmulpd %xmm1, %xmm0, %xmm0
	vaddsd %xmm0, %xmm1, %xmm1

	# x2[j] += A[i][j] * y_2[i]
	vmovupd %xmm3, %xmm2
	vmulsd  %xmm2, %xmm0, %xmm0
	movsd   (%r15), %xmm2
	vaddsd  %xmm0, %xmm2, %xmm2
	movsd   %xmm2, (%r15)

	# Advance
	addq  $8, %r14
	addq  $8, %r15
	addq  $8, %r16
	incq  %r11

	jmp   .tail_loop

.tail_done:
	# x1[i] += sum
	movsd  (%rsi, %r10, 8), %xmm0
	vaddsd %xmm1, %xmm0, %xmm0
	movsd  %xmm0, (%rsi, %r10, 8)

	# Advance to next row
	incq  %r10
	leaq  (%rax, %rdi, 8), %rax

	jmp   .row_loop

.end_outer:
	vzeroupper
	ret
	.size mvt, .-mvt
