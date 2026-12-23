	.text
	.globl mvt
	.type mvt, @function
mvt:
	# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
	# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

	# Save n in r13
	movq  %rdi, %r13

	# r12 = n & -4 (number of columns for vector part)
	leaq  -4(%rdi), %r12
	andq  %rdi, %r12

	# r10 = row index i
	xorq  %r10, %r10

	# rax = pointer to current row of A
	movq  %r9, %rax

	# r14 = 8*n (bytes per row of A)
	leaq  -1(%rdi), %r14
	shlq  $3, %r14

.row_loop:
	cmpq  %r13, %r10
	jge   .end_outer

	# Initialize accumulator ymm2
	vxorps %ymm2, %ymm2, %ymm2

	# Load and broadcast y_2[i]
	vmovupd (%r8, %r10, 8), %xmm3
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
	vmulpd %ymm1, %ymm0, %ymm0
	vaddpd %ymm0, %ymm2, %ymm2

	# x2[j..j+3] += A_row * y_2[i]
	# Load x2[j..j+3]
	vmovupd (%r15), %ymm1
	# A_row * y_2[i]
	vmulpd %ymm3, %ymm0, %ymm0
	# Add to x2
	vaddpd %ymm0, %ymm1, %ymm1
	# Store back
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
	vmovsd  (%r16), %xmm0
	# Load y_1[j]
	vmovsd  (%r14), %xmm1
	# Multiply and add to accumulator
	vmulpd %xmm1, %xmm0, %xmm0
	vaddsd %xmm0, %xmm1, %xmm1

	# x2[j] += A[i][j] * y_2[i]
	# Load x2[j]
	vmovsd  (%r15), %xmm2
	# A[i][j] * y_2[i]
	vmulsd  %xmm3, %xmm0, %xmm0
	# Add
	vaddsd  %xmm0, %xmm2, %xmm2
	# Store
	vmovsd  %xmm2, (%r15)

	# Advance
	addq  $8, %r14
	addq  $8, %r15
	addq  $8, %r16
	incq  %r11

	jmp   .tail_loop

.tail_done:
	# x1[i] += sum
	vmovsd  (%rsi, %r10, 8), %xmm0
	vaddsd %xmm1, %xmm0, %xmm0
	vmovsd  %xmm0, (%rsi, %r10, 8)

	# Advance to next row
	incq  %r10
	addq  %r14, %rax

	jmp   .row_loop

.end_outer:
	vzeroupper
	ret
	.size mvt, .-mvt
