	.text
	.globl mvt
	.type mvt, @function
mvt:
	# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
	# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

	# We'll use:
	# rdi = n
	# rsi = x1
	# rdx = x2
	# rcx = y_1
	# r8  = y_2
	# r9  = A (base pointer, we'll use it to advance)
	# r10 = row index i
	# r11 = column index j
	# r12 = rax = n & -4 (vectorized part length)
	# ymm2 = accumulator for dot product of row i with y_1
	# ymm3 = broadcast of y_2[i]

	movq  %rdi, %r10          # i = n (will be decremented, or we iterate forward)
	# Actually, let's iterate i from 0 to n-1
	# Use r10 as loop counter for rows, starting at 0
	
	xorq  %r10, %r10          # i = 0
	
	# Compute n & -4 for vectorized part
	andq  %rdi, %r12          # r12 = n & 3? No, we want n & -4
	# n & -4: 
	# -4 in two's complement for 64-bit: 0xFFFFFFFFFFFFFFFC
	# We can do: leaq -4(%rdi), %r12 ; andq %rdi, %r12
	leaq  -4(%rdi), %r12
	andq  %rdi, %r12          # r12 = n & -4

	# We'll process rows i = 0 to n-1
	# For each row:
	#   - Vector part: j = 0 to r12-1, step 4
	#   - Scalar part: j = r12 to n-1
	#   - Update x1[i] with dot product

	# Precompute pointer to current row of A
	movq  %r9, %rax           # rax = A + 8*i*... we'll track row pointer separately
	# Actually, let's use a separate pointer for the current row
	# We'll use rax as the pointer to the start of the current row

	movq  %r9, %rax           # rax = pointer to A[0][0]
	movq  %rdi, %r13          # save n in r13

.row_loop:
	cmpq  %r13, %r10
	jge   .end_outer

	# Initialize accumulator ymm2 to zero
	vxorps %ymm2, %ymm2, %ymm2

	# Load y_2[i] and broadcast to ymm3
	# y_2 is in r8
	movsd (%r8, %r10, 8), %xmm3
	vbroadcastsd %xmm3, %ymm3

	# Vector part: j from 0 to r12-1, step 4
	movq  %r12, %r11          # r11 = r12 (remaining columns in vector part)
	# We need a pointer to A[i][0] which is in rax
	# And pointers to y_1, x2, and A row

	# Save pointers
	movq  %rcx, %r14          # y_1 pointer
	movq  %rdx, %r15          # x2 pointer
	movq  %rax, %r16          # A row pointer

.vec_loop:
	cmpq  $0, %r11
	jle   .vec_done

	# Load 4 doubles from A row: A[i][j..j+3]
	vmovupd (%r16), %ymm0

	# Load 4 doubles from y_1[j..j+3]
	vmovupd (%r14), %ymm1

	# ymm2 += ymm0 * ymm1
	vmulps %ymm1, %ymm0, %ymm0
	vaddps %ymm0, %ymm2, %ymm2

	# For x2: x2[j..j+3] += A[i][j..j+3] * y_2[i]
	# ymm0 is A row, ymm3 is broadcast y_2[i]
	# product = ymm0 * ymm3
	vmulps %ymm3, %ymm0, %ymm0

	# Load current x2[j..j+3]
	vmovupd (%r15), %ymm1

	# x2[j..j+3] += product
	vaddps %ymm0, %ymm1, %ymm1
	vmovupd %ymm1, (%r15)

	# Advance pointers
	addq  $32, %r14           # y_1 += 4 doubles
	addq  $32, %r15           # x2 += 4 doubles
	addq  $32, %r16           # A row += 4 doubles
	subq  $4, %r11            # j += 4

	jmp   .vec_loop

.vec_done:
	# Reduce ymm2 to scalar
	# ymm2 has 4 double values; we need to sum them
	# Extract low 128 bits and high 128 bits, add them
	vextractf128 $1, %ymm2, %xmm0
	vaddsd %xmm0, %xmm2, %xmm2
	# Now xmm2 has two doubles: low and high of the sum
	# Extract and add again
	vextractps $1, %xmm2, %xmm0  # Wait, this is for floats. For doubles:
	# Actually, vextractf128 gave us the high 128 bits. Let me redo.
	# ymm2: [d0, d1, d2, d3] where d0 is at address 0
	# After vextractf128 $1, %ymm2, %xmm0: xmm0 = [d2, d3]
	# vaddsd %xmm0, %xmm2, %xmm2: this adds the lowest double of xmm0 (d2) to the lowest double of xmm2 (d0)
	# So xmm2 now = [d0+d2, d1]
	# We need to add d3 too. d3 is the second double in the original ymm2 high part.
	# Let me use a different approach: shuffle to get [d2, d3, d0, d1] or use vpermpd
	# Simpler: extract each and add
	
	# Let me restart the reduction:
	vmovhps %xmm0, %xmm1      # Hmm, this is getting messy. Let me use a cleaner method.
	# 
	# ymm2 = [a, b, c, d]
	# We want a+b+c+d
	# vextractf128 $1, %ymm2, %xmm0  => xmm0 = [c, d]
	# vaddsd %xmm0, %xmm2, %xmm2    => xmm2 = [a+c, b]
	# Now we need to add d. d is the high double of the original high part.
	# We can use vextractps or vextractf128 differently.
	# 
	# Alternative: use vshufpd to get [c, d, a, b] then add
	# Or: vextractf128 $1, %ymm2, %xmm0
	#      vextractf128 $0, %ymm2, %xmm1
	#      vaddpd %xmm0, %xmm1, %xmm1   => xmm1 = [a+c, b+d]
	#      vaddsd %xmm1, %xmm1, %xmm1   => Hmm, vaddsd adds lowest doubles
	#      Actually: vaddpd adds element-wise: [a+c, b+d]
	#      Then to sum the two: extract the high and add to low
	#      movhlps %xmm1, %xmm1 or vextractps
	# 
	# Let me just do it step by step with simple operations:
	
	# Clean approach:
	vextractf128 $1, %ymm2, %xmm0
	vextractf128 $0, %ymm2, %xmm1
	vaddpd %xmm0, %xmm1, %xmm1     # xmm1 = [a+c, b+d]
	# Now add the two elements of xmm1
	# Get the high double and add to low
	movhlps %xmm1, %xmm0           # xmm0 = [b+d, b+d] (on 32-bit), but on 64-bit movhlps duplicates
	# Actually movhlps on 64-bit: xmm0 = [xmm1[1], xmm1[1]] = [b+d, b+d]
	vaddsd %xmm0, %xmm1, %xmm1     # xmm1[0] += xmm0[0] => (a+c) + (b+d)
	
	# Now xmm1 contains the sum in the lowest double
	
	# Scalar tail: j from r12 to n-1
	movq  %r12, %r11              # r11 = starting column for scalar part
	cmpq  %r13, %r11
	jge   .tail_done

	# r16 points to A[i][r12] after vector loop
	# r14 points to y_1[r12]
	# r15 points to x2[r12]
	# We need to continue with scalar processing
	
.tail_loop:
	cmpq  %r13, %r11
	jge   .tail_done

	# Load A[i][j]
	movsd (%r16), %xmm0
	# Load y_1[j]
	movsd (%r14), %xmm1
	# Multiply
	vmulpd %xmm1, %xmm0, %xmm0
	# Add to accumulator (in xmm1, lowest double)
	vaddsd %xmm0, %xmm1, %xmm1
	
	# x2[j] += A[i][j] * y_2[i]
	# ymm3 has y_2[i] broadcast, use lowest double
	vmovupd %xmm3, %xmm2          # Get y_2[i] into xmm2
	vmulsd %xmm2, %xmm0, %xmm0    # A[i][j] * y_2[i]
	movsd (%r15), %xmm2
	vaddsd %xmm0, %xmm2, %xmm2
	movsd %xmm2, (%r15)
	
	# Advance
	addq  $8, %r14
	addq  $8, %r15
	addq  $8, %r16
	incq  %r11
	
	jmp   .tail_loop

.tail_done:
	# Update x1[i] = x1[i] + sum
	# Sum is in xmm1
	movsd (%rsi, %r10, 8), %xmm0
	vaddsd %xmm1, %xmm0, %xmm0
	movsd %xmm0, (%rsi, %r10, 8)
	
	# Advance to next row
	incq  %r10
	addq  %rdi, %r12_temp          # Hmm, we need to add 8*n to the row pointer
	# rax was the row pointer, we need to advance by 8*n
	leaq  (%rax, %rdi, 8), %rax
	
	jmp   .row_loop

.end_outer:
	vzeroupper
	ret
	.size mvt, .-mvt
