	.text
	.globl spmv
	.type spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# rdi = nrows
# rsi = ncols
# rdx = rowptr
# rcx = col
# r8  = val
# r9  = x
# (stack) -> y

spmv:
	# Save callee-saved registers
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15

	# Load stack argument y into r10
	movq 48(%rsp), %r10

	# r11 = row index i = 0
	xor %r11d, %r11d

	# Loop over rows
.Lrow_loop:
	cmp %rdi, %r11
	jge .Ldone

	# r12 = rowptr[i]
	movq (%rdx, %r11, 8), %r12
	# r13 = rowptr[i+1]
	movq 8(%rdx, %r11, 8), %r13
	# Accumulator for row dot product
	xorpd %xmm0, %xmm0   # acc = 0.0

	# Check if row is empty
	cmp %r12, %r13
	je .Lstore_row

	# r14 = k = rowptr[i]
	mov %r12, %r14

	# Try to process 4 elements at a time using AVX2
	mov %r13, %rax
	sub %r12, %rax   # rax = number of nonzeros in this row
	mov %rax, %rbx
	and $3, %rbx     # remainder after 4-blocks
	sub %rbx, %rax   # number of elements in full 4-blocks
	je .Lscalar_loop

	# r15 = end of vectorizable section
	leaq (%r12, %rax), %r15

	# Process 4 elements at a time
.Lvector_loop:
	cmp %r15, %r14
	jge .Lscalar_loop

	# Load 4 column indices
	vmovupd (%rcx, %r14, 8), %ymm1   # but these are longs, so we use 32-byte loads with conversion trick
	# Actually, we need to handle col indices as longs (8 bytes). For AVX2, we can load 4 doubles from val,
	# and then gather x[col] for each. Use vgatherdpd (AVX2).
	vmovupd (%r8, %r14, 8), %ymm2    # val[k..k+3]
	# Gather x[col[k]] using the col indices
	# We need col as long integers; load them into ymm3 (4 doubles? No, 4 longs)
	# Better approach: gather uses xmm indices (32-bit), but col is 64-bit.
	# We'll load col as 4 longs into ymm3 (interpret as integers)
	vmovdqu (%rcx, %r14, 8), %ymm3   # 4 longs
	# Use vgatherdpd: we need indices in xmm (32-bit). We extract lower 32 bits of each long? Not safe.
	# Instead, we'll do scalar conversion: but that defeats vectorization.
	# Since we have no guarantee col fits in 32-bit, we cannot use gather with 32-bit indices.
	# So we'll vectorize by loading val and gather x manually: we can load 4 x-values using
	# vpgatherqq (AVX2) for gather quadword indices.
	# AVX2's vpgatherqq uses ymm index and ymm destination, with mask.

	# We'll do:
	# Load col indices into ymm3 (as 4 int64)
	vmovdqu (%rcx, %r14, 8), %ymm3
	# Setup mask = all ones (we will use all 4)
	vpcmpeqq %ymm4, %ymm4, %ymm4   # all ones
	# Gather x[col[k]] into ymm5
	vpgatherqq %ymm4, (%r9, %ymm3, 8), %ymm5
	# Multiply val[k] * x[col[k]]
	vmulpd (%r8, %r14, 8), %ymm5, %ymm6
	# Accumulate
	vaddpd %ymm6, %ymm0, %ymm0

	# Advance k by 4
	add $4, %r14
	jmp .Lvector_loop

.Lscalar_loop:
	# Since remainder and any leftover after vector loop
	cmp %r13, %r14
	jge .Lfinish_row

	# Scalar iteration
	movq (%rcx, %r14, 8), %rax
	vmovsd (%r8, %r14, 8), %xmm1
	vmulsd (%r9, %rax, 8), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0

	inc %r14
	jmp .Lscalar_loop

.Lfinish_row:
	# Reduce ymm0 (4 doubles) to scalar
	vextractf128 $1, %ymm0, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0
	vpermilpd $1, %xmm0, %xmm1
	vaddpd %xmm1, %xmm0, %xmm0

.Lstore_row:
	# y[i] = acc (in xmm0)
	vmovsd %xmm0, (%r10, %r11, 8)

	# Next row
	inc %r11
	jmp .Lrow_loop

.Ldone:
	# Restore callee-saved registers
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret
	.size spmv, .-spmv
