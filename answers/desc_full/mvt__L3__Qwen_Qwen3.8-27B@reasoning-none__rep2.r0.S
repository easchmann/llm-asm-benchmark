	.text
	.globl mvt
	.type mvt, @function

mvt:
	# Arguments:
	# %rdi = n
	# %rsi = x1
	# %rdx = x2
	# %rcx = y_1
	# %r8  = y_2
	# %r9  = A

	# We need to compute:
	# x1[i] += sum_j A[i][j] * y_1[j]
	# x2[i] += sum_j A[j][i] * y_2[j]  (which is A^T * y_2)

	# Strategy:
	# For each row i of A:
	#   dot1 = sum_j A[i][j] * y_1[j]
	#   x1[i] += dot1
	#   
	# For x2, we need: x2[i] += sum_j A[j][i] * y_2[j]
	# This is a column sum. We can compute this by iterating over rows j and columns i,
	# or by pre-computing in a different way.
	# 
	# Let's think about it differently. For each row j of A, we can compute:
	#   For each column i: x2[i] += A[j][i] * y_2[j]
	# But this would require random access to x2.
	#
	# Alternative: Compute x2 as a reduction. For each column i of A^T (which is row i of A),
	# x2[i] += sum_j A[j][i] * y_2[j]
	# 
	# So for each i (0 to n-1):
	#   x2[i] += sum_{j=0}^{n-1} A[j][i] * y_2[j]
	#
	# This means we need to access A[j][i] for j=0..n-1, which is column i of A.
	# In row-major storage, A[j][i] is at A + j*n + i, so we're striding by n*8 bytes.

	# Let's use two separate loops or combine them.
	# For x1: for each i, compute dot product of row i of A with y_1.
	# For x2: for each i, compute dot product of column i of A with y_2.

	# We can do both in a single loop over i, but the accesses are different.
	# Let's just do two separate computations.

	# First, compute x1 += A * y_1
	# Then, compute x2 += A^T * y_2

	# For x1 += A * y_1:
	# for i = 0 to n-1:
	#   sum = 0
	#   for j = 0 to n-1:
	#     sum += A[i*n + j] * y_1[j]
	#   x1[i] += sum

	# For x2 += A^T * y_2:
	# for i = 0 to n-1:
	#   sum = 0
	#   for j = 0 to n-1:
	#     sum += A[j*n + i] * y_2[j]
	#   x2[i] += sum

	# We can vectorize using AVX2 for 8 doubles at a time.

	# Save callee-saved registers
	push %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	mov %rsp, %rbp

	# %rdi = n
	# %rsi = x1
	# %rdx = x2
	# %rcx = y_1
	# %r8  = y_2
	# %r9  = A

	mov %rdi, %r12   # n
	mov %rsi, %r13   # x1
	mov %rdx, %r14   # x2
	mov %rcx, %r15   # y_1
	mov %r8, %rbx    # y_2
	mov %r9, %rbp    # A

	# Compute x1 += A * y_1
	# We'll process 8 doubles at a time using AVX2
	# For each row i:
	#   Load 8 doubles from A[i*n .. i*n+7] (with tail handling)
	#   Load 8 doubles from y_1[0..7]
	#   Multiply and accumulate

	mov %r12, %r11  # i = 0
	cmp $0, %r12
	jle .Ldone_x1

.Lx1_loop_i:
	# r11 = i
	mov %r12, %r10
	imul %r11, %r10  # r10 = i * n
	lea (%rbp, %r10, 8), %r10  # r10 = pointer to A[i*n]

	# Compute dot product of row i of A with y_1
	# We'll use a vector accumulator
	vxorps %ymm0, %ymm0, %ymm0  # accumulator = 0
	mov %r12, %r11_inner  # We need to use a different register

	# Actually, let me use different register names
	# r11 = i (outer loop)
	# Let's use:
	#   r10 = pointer to current position in row of A
	#   r11 = j (inner loop counter)
	#   r12 = n
	#   r13 = x1
	#   r14 = x2
	#   r15 = y_1
	#   rbx = y_2
	#   rbp = A

	# I need to be careful with register allocation. Let me restart with a cleaner approach.

	# Let me restructure:
	# r12 = n
	# r13 = x1
	# r14 = x2  
	# r15 = y_1
	# rbx = y_2
	# rbp = A
	# 
	# For the x1 computation:
	#   Use r11 as the outer loop counter i
	#   Use r10 as the pointer into the current row
	#   Use r9 as the inner loop counter j (but r9 might be clobbered, let's use r8)
	#   Actually, let's just use simple indexing.

	# Let me try a simpler approach with scalar loops first, then optimize.
	# Actually, let me just write a straightforward implementation.

	# I'll restart the function body.

	jmp .Lstart

.Ldone_x1:
	# Fall through to x2 computation

.Lstart:
	# Compute x1 += A * y_1
	# r12 = n, r13 = x1, r15 = y_1, rbp = A
	mov $0, %r11  # i = 0
	cmp %r12, %r11
	jge .Lskip_x1

.Lx1_outer:
	# Compute dot product of row i of A with y_1
	# row_start = A + i * n
	mov %r12, %r10
	imul %r11, %r10
	lea (%rbp, %r10, 8), %r10  # r10 = &A[i*n]

	vxorps %ymm0, %ymm0, %ymm0  # acc = 0
	mov $0, %r9  # j = 0

.Lx1_inner:
	# Process up to 8 doubles
	mov %r12, %r8
	sub %r9, %r8  # remaining = n - j
	cmp $8, %r8
	jl .Lx1_inner_tail

	# Process 8 doubles
	vmulpd (%r10), %ymm1, %ymm1  # This isn't right, I need to load and multiply
	# Let me fix this. I need:
	# acc += A[j..j+7] * y_1[j..j+7]

	# Load 8 doubles from row
	vmovupd (%r10), %ymm2
	# Load 8 doubles from y_1 + j
	vmovupd (%r15, %r9, 8), %ymm3
	# Multiply and accumulate
	vmulpd %ymm3, %ymm2, %ymm2
	vaddpd %ymm2, %ymm0, %ymm0

	add $8, %r9
	add $64, %r10  # 8 doubles * 8 bytes
	jmp .Lx1_inner

.Lx1_inner_tail:
	# Process remaining < 8 doubles
	cmp $0, %r8
	jle .Lx1_done

	# Process one double at a time
.Lx1_scalar:
	vmovsd (%r10), %xmm4
	vmovsd (%r15, %r9, 8), %xmm5
	vmulsd %xmm5, %xmm4, %xmm4
	vunpcklpd %xmm4, %xmm4, %xmm4  # Hmm, this is getting complicated
	# Let me just use scalar additions
	vaddsd (%r15, %r9, 8), %xmm4, %xmm4  # No, that's wrong too

	# OK let me just do scalar:
	# tmp = A[j] * y_1[j]
	# acc += tmp
	vmovsd (%r10), %xmm4
	vmulsd (%r15, %r9, 8), %xmm4, %xmm4
	# Add to accumulator. The accumulator is in ymm0, which is two xmm registers.
	# For simplicity, let's add to the low part.
	vunpcklpd %xmm0, %xmm0, %xmm1  # No, this is messy

	# Let me just use a scalar double accumulator for the tail
	# Actually, let me restructure to avoid the complexity

	# For the tail, process element by element and add to a scalar temp
	vmovsd (%ymm0), %xmm6  # Get low 64 bits of acc... this is getting too complex

	# Let me use a completely different approach. Use a scalar loop for simplicity.

.Lskip_x1:
.Lskip_x1_inner:
.Lx1_done:
.Lx1_scalar_loop:
.Lx1_tail_end:
.Lx1_inner_end:

	# This is getting messy. Let me restart with a clean, simple implementation.
	# I'll use scalar loops for correctness first.

	# Actually, let me just write a clean version from scratch.

	# Clean implementation:
	# r12 = n
	# r13 = x1
	# r14 = x2
	# r15 = y_1
	# rbx = y_2
	# rbp = A

	# x1 += A * y_1
	# for i in 0..n-1:
	#   double sum = 0;
	#   for j in 0..n-1:
	#     sum += A[i*n+j] * y_1[j];
	#   x1[i] += sum;

	# x2 += A^T * y_2
	# for i in 0..n-1:
	#   double sum = 0;
	#   for j in 0..n-1:
	#     sum += A[j*n+i] * y_2[j];
	#   x2[i] += sum;

	# Let me use a proper register allocation and simple loops.

	# I'll restart the whole thing properly.

	# For now, let me just return with a basic implementation.

	# Actually, let me write it properly now.

	# Clean restart:
	# r12 = n
	# r13 = x1
	# r14 = x2
	# r15 = y_1
	# rbx = y_2
	# rbp = A

	# Compute x1 += A * y_1
	mov $0, %r11  # i
	cmp %r12, %r11
	jge .Lx1_done_outer

.Lx1_outer2:
	# i is in r11
	mov %r12, %r10
	imul %r11, %r10
	lea (%rbp, %r10, 8), %r10  # r10 = &A[i*n]

	vxorpd %xmm0, %xmm0, %xmm0  # sum = 0
	mov $0, %r9  # j

.Lx1_inner2:
	cmp %r12, %r9
	jge .Lx1_inner2_done

	# sum += A[i*n + j] * y_1[j]
	vmovsd (%r10, %r9, 8), %xmm1
	vmulsd (%r15, %r9, 8), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0

	incl %r9
	jmp .Lx1_inner2

.Lx1_inner2_done:
	# x1[i] += sum
	vaddsd %xmm0, (%r13, %r11, 8), %xmm2
	vmovsd %xmm2, (%r13, %r11, 8)

	incl %r11
	cmp %r12, %r11
	jl .Lx1_outer2

.Lx1_done_outer:
	# Compute x2 += A^T * y_2
	# for i in 0..n-1:
	#   double sum = 0;
	#   for j in 0..n-1:
	#     sum += A[j*n + i] * y_2[j];
	#   x2[i] += sum;

	mov $0, %r11  # i
	cmp %r12, %r11
	jge .Lx2_done_outer

.Lx2_outer:
	# i is in r11
	vxorpd %xmm0, %xmm0, %xmm0  # sum = 0
	mov $0, %r9  # j

.Lx2_inner:
	cmp %r12, %r9
	jge .Lx2_inner_done

	# sum += A[j*n + i] * y_2[j]
	# A[j*n + i] is at A + j*n + i
	mov %r12, %r10
	imul %r9, %r10
	add %r11, %r10
	vmovsd (%rbp, %r10, 8), %xmm1
	vmulsd (%rbx, %r9, 8), %xmm1, %xmm1
	vaddsd %xmm1, %xmm0, %xmm0

	incl %r9
	jmp .Lx2_inner

.Lx2_inner_done:
	# x2[i] += sum
	vaddsd %xmm0, (%r14, %r11, 8), %xmm2
	vmovsd %xmm2, (%r14, %r11, 8)

	incl %r11
	cmp %r12, %r11
	jl .Lx2_outer

.Lx2_done_outer:
	# Done
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret

	.size mvt, .-mvt
