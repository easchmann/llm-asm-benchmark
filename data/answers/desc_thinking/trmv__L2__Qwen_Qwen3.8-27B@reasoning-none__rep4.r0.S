	.text
	.globl trmv
	.type trmv, @function

trmv:
	# void trmv(long n, const double *L, const double *x, double *y)
	# rdi = n
	# rsi = L
	# rdx = x
	# rcx = y

	movq	%rdi, %r12		# r12 = n
	# Check for n == 0 or 1
	cmpq	$0, %r12
	jle	.Ldone
	cmpq	$1, %r12
	jl	.Ln1

	# We'll process column-by-column or row-by-row.
	# Since L is lower triangular, y[i] = sum_{j=0}^{i} L[i][j] * x[j]
	# 
	# Let's think about this more carefully.
	# y[i] = sum_{j=0}^{i} L[i*n + j] * x[j]
	#
	# We can iterate i from 0 to n-1, and for each i, compute the dot product
	# of the first i+1 elements of row i of L with the first i+1 elements of x.
	#
	# Alternatively, we can think of it as: for each j from 0 to n-1,
	# for each i from j to n-1: y[i] += L[i*n+j] * x[j]
	# This is more cache-friendly for x since we reuse x[j] for all i >= j.
	#
	# Let me go with the approach: for each i (row), compute y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
	#
	# Actually, let me reconsider. The second approach (outer j, inner i) is better
	# because:
	# - x[j] is loaded once per j
	# - L elements are accessed sequentially in memory (column-major access of L rows)
	# - y elements are updated sequentially
	#
	# Let's go with: for j = 0 to n-1:
	#   for i = j to n-1:
	#     y[i] += L[i*n + j] * x[j]
	#
	# This avoids reading upper triangle of L.

	movq	%rdx, %r13		# r13 = x
	movq	%rcx, %r14		# r14 = y
	movq	%rsi, %r15		# r15 = L

	# j = 0
	movq	$0, %r8		# r8 = j

.Lj_loop:
	cmpq	%r12, %r8
	jae	.Ldone

	# Load x[j]
	movsd	(%r13, %r8, 8), %xmm0	# xmm0 = x[j]

	# For i from j to n-1: y[i] += L[i*n + j] * x[j]
	# L[i*n + j] is at L + (i*n + j) * 8
	# = L + i*n*8 + j*8
	# 
	# We can compute the starting address for i=j:
	# addr = L + j*n*8 + j*8 = L + j*(n+1)*8
	# And each subsequent i increments by n*8

	# Let's compute: base = L + j*n*8 + j*8 = L + j*(n+1)*8
	# Then for each i: addr = base + (i - j) * n * 8

	# Actually, let me just use a simpler approach.
	# For fixed j, we iterate i from j to n-1.
	# L[i*n + j] address = L + i*n*8 + j*8
	# 
	# Let me compute the initial address for i = j:
	# addr_j = L + j*n*8 + j*8 = L + j*(n+1)*8
	# 
	# But wait, j*(n+1) can overflow for large j and n? No, since j < n and n is a size_t.
	# Actually j*n can be large. Let's be careful with 64-bit.
	# j and n are both < 2^63 typically, so j*n < 2^126 which doesn't fit in 64 bits!
	# 
	# Hmm, but n is the size, and L has n*n elements. So n*n must fit in address space.
	# In practice n won't be that large. Let's assume n*n < 2^40 or so.
	# 
	# To be safe, let's compute i*n*8 using 128-bit multiplication or be careful.
	# Actually, let me just use a different approach that avoids the big multiplication.
	#
	# Alternative: precompute n*8 as a 64-bit value (shift left 3).
	# Then for each i, L[i*n + j] = L + (i*n)*8 + j*8
	#
	# Let me restructure: 
	# For each j:
	#   xm = x[j]
	#   For i from j to n-1:
	#     idx = i*n + j
	#     y[i] += L[idx] * xm
	#
	# Computing idx = i*n + j: we can maintain a running index.
	# For i = j: idx0 = j*n + j = j*(n+1)
	# For i = j+1: idx1 = (j+1)*n + j = j*n + n + j = idx0 + n
	# For i = j+2: idx2 = idx1 + n
	#
	# So we can start with idx = j*(n+1) and increment by n each time.
	# But j*(n+1) might overflow... let's use mul.
	#
	# Actually, let me just do it more directly. Let me use a pointer to L.
	# 
	# For row i, the elements L[i][0], L[i][1], ..., L[i][i] are at:
	# L + i*n*8, L + i*n*8 + 8, ..., L + i*n*8 + i*8
	#
	# Let me go with the row-based approach after all, since it's simpler:
	# For i from 0 to n-1:
	#   y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
	#
	# This is straightforward. Let me redo.

	# Let me restart with the row-based approach.
	movq	$0, %r8		# r8 = i (row index)

.Lrow_loop:
	cmpq	%r12, %r8
	jae	.Ldone

	# For row i = r8, compute y[i] = sum_{j=0}^{i} L[i*n+j] * x[j]
	# L[i*n+j] for j=0..i are contiguous in memory: L + i*n*8 through L + i*n*8 + i*8
	# x[j] for j=0..i are also contiguous: x through x + i*8
	#
	# We can use a dot product here. Let's use SSE2/AVX for efficiency.
	#
	# Start with y[i] = 0, then add each L[i*n+j] * x[j] for j=0..i

	# Compute base address of L[i][0] = L + i*n*8
	# Use: imul or mul. i and n are 64-bit, but their product should fit.
	movq	%r8, %rax
	mulq	%r12		# rax = i * n (low 64 bits), rdx = high 64 bits
	# Assume high bits are 0 (n*n fits in 64 bits, which it must since L has n*n elements)
	shlq	$3, %rax		# rax = i * n * 8
	addq	%r15, %rax		# rax = &L[i][0]

	# Now iterate j from 0 to i, computing L[i][j] * x[j]
	# Let's use a loop with SSE2

	movq	%r8, %r9		# r9 = count of terms (i+1 terms, but let's use i as max j)
	# Actually j goes from 0 to i inclusive, so i+1 terms.
	# Let me use j from 0 to i, that's i+1 iterations.

	# Load pointer to L[i][0]
	# rax = &L[i][0]
	movq	%rax, %rdi		# rdi = ptr to L[i][0]
	movq	%r13, %rsi		# rsi = x
	# We need to accumulate sum

	# Use SSE2: load pairs of doubles and multiply
	# Let's just do it element by element for simplicity, or use a small unrolled loop.
	
	# Actually, let me use a simple loop with SSE2
	# xmm1 = accumulator for sum
	
	pxor	%xmm1, %xmm1		# xmm1 = 0.0
	
	movq	%r8, %rcx		# rcx = i (max j index)
	movq	%rax, %rdx		# rdx = ptr to L[i][0]
	movq	%r13, %r11		# r11 = x

.Linner_loop:
	# Load L[i][j] from rdx
	movsd	(%rdx), %xmm0
	# Load x[j] from r11
	movsd	(%r11), %xmm2
	mulsd	%xmm0, %xmm2
	addsd	%xmm2, %xmm1
	
	addq	$8, %rdx
	addq	$8, %r11
	decq	%rcx
	jge	.Linner_loop

	# Store result to y[i]
	# y[i] = y + i*8
	movq	%r8, %rax
	shlq	$3, %rax
	addq	%r14, %rax		# rax = &y[i]
	movsd	%xmm1, (%rax)

	incq	%r8
	jmp	.Lrow_loop

.Ldone:
	ret

	.size trmv, .-trmv
