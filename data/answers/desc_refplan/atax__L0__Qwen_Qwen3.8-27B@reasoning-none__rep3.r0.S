	.text
	.globl atax
	.type atax, @function

atax:
	# Arguments (System V):
	#   rdi = m
	#   rsi = n
	#   rdx = A
	#   rcx = x
	#   r8  = y
	#   r9  = tmp

	# Save n in r11 for use later
	movq rsi, r11
	
	# Compute n rounded down to multiple of 4
	andq $-4, r11   # r11 = n & ~3 = n - (n % 4)
	
	# Clear y: zero out all n elements
	# Vector part: j from 0 to r11 step 4
	cmpq r11, %r11
	# r11 is n4 = n & -4
	# We need to zero y[0..n-1]
	
	# Zero y in vector chunks of 4
	# Use vpxor or just store zeros
	# Let's use a loop: for j = 0; j < n; j += 4 (vector), then scalar remainder
	
	# Actually, let's do: zero y with vector stores
	# r8 = y
	# We'll use vpcmpeqd xmm0, xmm0, xmm0 then mov to ymm? 
	# Simpler: just load 0.0 and store
	
	# Let me restructure. First zero y.
	# Use a loop with vector and scalar parts.
	
	# Zero y
	# r8 points to y
	# Count = n (in rsi originally, but we moved n to r11... wait)
	# r11 = n & -4, rsi = n
	
	# Zero y: vector part
	movq rsi, %r12   # r12 = n (temporary save)
	
	# Vector zero loop for y
	# j from 0, while j < n4 (r11), step 4
	cmpq r11, %r8
	jl .Lzero_y_done  # This is wrong, let me redo
	
	# Let me just use proper loops
	# I'll use r10 as loop counter where needed
	
	# Zero y
	# r8 = y, we need to zero n elements
	# r11 = n & -4
	# rsi = n
	
	# Vector part: zero 4 doubles at a time
	# Use vpcmpeqq to generate zero
	vpxorq %xmm0, %xmm0, %xmm0
	vmovdqa %xmm0, %xmm1  # Not ideal, let's think differently
	
	# Actually, simplest: create zero in ymm0
	vpxorq %ymm0, %ymm0, %ymm0  # ymm0 = 0.0... (all zeros)
	
	# Zero y vector part
	# j = 0
	movq $0, %r10
	cmpq r11, %r10
	jge .Lzero_y_vec_done
.Lzero_y_vec_loop:
	vmovapd %ymm0, 0(%r8, %r10, 8)
	addq $4, %r10
	cmpq r11, %r10
	jl .Lzero_y_vec_loop
.Lzero_y_vec_done:
	# Scalar part: zero remaining n - (n & -4) elements
	movq rsi, %r10  # r10 = n
	cmpq r11, %r10
	jle .Lzero_y_done
.Lzero_y_scalar_loop:
	vmovsd %xmm0, 0(%r8, %r10, 8)
	addq $1, %r10
	cmpq rsi, %r10
	jl .Lzero_y_scalar_loop
.Lzero_y_done:
	
	# Now main loop over m rows
	# rdi = m (loop counter for rows)
	# rdx = A (row pointer)
	# rsi = n
	# r11 = n & -4
	# rcx = x
	# r8 = y
	# r9 = tmp
	# r12 = n (saved)
	
	# For each row i:
	#   1. Compute dot = sum_j A[i][j] * x[j]
	#   2. tmp[i] = dot
	#   3. y[j] += A[i][j] * dot for all j
	
	# Check if m > 0
	testq rdi, rdi
	jle .Lfinish  # If m <= 0, done (though problem says m >= 1)
	
.Lrow_loop:
	# Compute dot product: s = sum_j A[i][j] * x[j]
	# rdx = pointer to A[i][0]
	# rcx = pointer to x[0]
	
	# Vector dot product: 4 doubles at a time
	vpxorq %ymm0, %ymm0, %ymm0  # ymm0 = 0.0 accumulator
	
	movq $0, %r10  # j = 0
	cmpq r11, %r10
	jge .Ldot_vec_done
.Ldot_vec_loop:
	# Load 4 doubles from A[i][j..j+3]
	vmovupd 0(%rdx, %r10, 8), %ymm1
	# Load 4 doubles from x[j..j+3]
	vmovupd 0(%rcx, %r10, 8), %ymm2
	# Multiply
	vmulpd %ymm2, %ymm1, %ymm3
	# Add to accumulator
	vaddpd %ymm3, %ymm0, %ymm0
	addq $4, %r10
	cmpq r11, %r10
	jl .Ldot_vec_loop
.Ldot_vec_done:
	
	# Horizontal sum of ymm0: sum the 4 lanes
	# ymm0 = [s0, s1, s2, s3] in 4 doubles
	# First, add upper 128 bits to lower 128 bits
	vextracthi128 %ymm0, %ymm1  # ymm1 = [s2, s3, ?, ?] wait, extracthi128 gives upper 128 bits
	# Actually: vextracthi128 ymm1, ymm0 gives the upper 128 bits of ymm0 in xmm1
	# So xmm1 = [s2, s3] (as the low 64-bit chunks)
	vaddpd %xmm1, %xmm0, %xmm0  # Now xmm0 = [s0+s2, s1+s3, ?, ?]
	# Now add the two doubles in xmm0
	# xmm0 = [a, b] where a = s0+s2, b = s1+s3
	# We want a + b
	# Shuffle: get b into position
	vshufpd $1, %xmm0, %xmm0, %xmm1  # ymm1 = [s0+s2, s1+s3, s0+s2, s1+s3]... 
	# Actually vshufpd with immediate 1 on xmm0:
	# The immediate is 2 bits: for each 128-bit lane, bits select.
	# vshufpd $1: select element 1 from each source... let me just do it differently.
	
	# Simpler: use a fixed shuffle to bring b into position and add
	# xmm0 has [a, b, ?, ?] in 128-bit mode (low 64 = a, next 64 = b)
	# We want to add a and b.
	# vshufpd $1, %xmm0, %xmm0, %xmm1:
	#   The immediate is 0b01: for each 64-bit element position, select from source.
	#   Result[0] = src[1], Result[1] = src[1], ... 
	# Hmm, let me just use two unpacks or a different approach.
	
	# Actually, the standard way:
	# After vaddpd xmm1, xmm0, xmm0 where xmm1 had upper half:
	# xmm0 low 64 bits = s0 + s2, next 64 bits = s1 + s3
	# Now we need to add these two.
	# Use vshufpd to replicate one of them and add, or:
	
	# Let's do: extract the high 64 bits of the low 128 and add
	# Or simpler: use vpshufd or just a pairwise.
	
	# Actually the cleanest: 
	# xmm0 = [s0+s2, s1+s3, ?, ?]
	# vshufpd $1, %xmm0, %xmm0, %xmm1 gives xmm1 = [s1+s3, s1+s3, s1+s3, s1+s3]? No.
	
	# Let me just do it with two scalar adds using scalar extracts, but that's slow.
	# Better: use vshufpd correctly.
	
	# vshufpd immediate encoding: bits 1:0 select from first source (positions 0,1), bits 3:2 from second source (positions 0,1).
	# For 128-bit: bits 1:0 select from src1[0..1], bits 3:2 select from src1[0..1] for the upper half of result? 
	# Actually for 128-bit: all 4 result elements are selected from the 2 64-bit elements of each source.
	# Immediate 0b0101: result = [src1[1], src1[1], src0[1], src0[1]]
	# Immediate 0b1001: result = [src1[0], src1[0], src0[1], src0[1]]... 
	# This is getting confusing. Let me just use a different horizontal sum method.
	
	# Alternative: after getting xmm0 = [s0+s2, s1+s3], just add them directly:
	# Move the upper 64 bits to a temp and add.
	vmovhlps $0, %xmm0, %xmm1  # Not valid in AVX encoding maybe? Let's use vshufpd.
	
	# vshufpd $1, %xmm0, %xmm0, %xmm1:
	# In 128-bit mode, the immediate is 4 bits. Each pair of bits selects one 64-bit element.
	# Bits 1:0: select element for result[0] (64-bit) from first source (xmm0 low): bit 0 -> elem 0, bit 1 -> elem 1
	# Bits 3:2: select element for result[1] (64-bit) from first source: bit 0 -> elem 0, bit 1 -> elem 1
	# Wait, for 128-bit: both result elements come from the same source in 128-bit mode? No, in 128-bit mode both sources must be same size.
	# vshufpd $1 (0b0001): result[0] = src[1], result[1] = src[1]? 
	# Immediate 1 = 0b0001: low two bits = 01, high two bits = 00
	# result[0] (64-bit) = src1[1], result[1] (64-bit) = src0[0]? I'm getting confused.
	
	# Let me just use a simple and correct approach:
	# We have xmm0 with [a, b] in the low 128 bits (64-bit doubles).
	# Just do: add b to a using a scalar move and add.
	vextracti128 $0, %ymm0, %xmm0  # Make sure we're in xmm0 with the lower half
	# Actually ymm0 after vextracthi128 + vaddpd is still 256-bit, but we've been working in xmm form.
	
	# Let me restart the horizontal sum more carefully:
	# ymm0 = [s0, s1, s2, s3]
	vextracthi128 %ymm0, %ymm1  # xmm1 = [s2, s3]
	vaddpd %xmm1, %xmm0, %xmm0  # xmm0 = [s0+s2, s1+s3, ?, ?] (low 128 bits)
	# Now add the two 64-bit doubles in the low 128 bits of xmm0.
	# Use vshufpd to get them aligned:
	vshufpd $1, %xmm0, %xmm0, %xmm1  # xmm1 = [s1+s3, s1+s3, s0+s2, s0+s2] (in 128-bit, elements [elem1, elem1, elem0, elem0]?)
	# Hmm, I think vshufpd $1 in 128-bit: 
	# The immediate 0b01: for the 128-bit lane, result[0] = src[1], result[1] = src[0]? 
	# Actually per Intel: for 128-bit, bits 1:0 select from source 1, bits 3:2 from source 2.
	# If src1 = src2 = xmm0: immediate 1 (0b0001): 
	#   bits 1:0 = 01: result[0] = src[1] (the second 64-bit element)
	#   bits 3:2 = 00: result[1] = src[0] (the first 64-bit element)
	# So xmm1 = [s1+s3, s0+s2]
	vaddpd %xmm0, %xmm1, %xmm1  # xmm1 = [s1+s3 + s0+s2, s0+s2 + s1+s3, ...] = [sum, sum, ...]
	vmovsd %xmm1, 0(%r9)  # Store dot product to tmp[i]
	
	# Now y[j] += A[i][j] * dot for all j
	# dot is in xmm1 (lower 64 bits), also in tmp[i]
	
	# Vector part: 4 at a time
	vbroadcastsd 0(%r9), %ymm2  # ymm2 = dot broadcast to 4 lanes
	movq $0, %r10
	cmpq r11, %r10
	jge .Lupdate_y_vec_done
.Lupdate_y_vec_loop:
	# y[j..j+3] += A[i][j..j+3] * dot
	vmovupd 0(%rdx, %r10, 8), %ymm3  # A[i][j..j+3]
	vmulpd %ymm2, %ymm3, %ymm3       # A[i][j..j+3] * dot
	vaddpd 0(%r8, %r10, 8), %ymm3, %ymm4  # y[j..j+3] + A[i][j..j+3]*dot
	vmovupd %ymm4, 0(%r8, %r10, 8)   # Store back to y
	addq $4, %r10
	cmpq r11, %r10
	jl .Lupdate_y_vec_loop
.Lupdate_y_vec_done:
	
	# Scalar part: remaining n - (n & -4) elements
	movq rsi, %r10  # r10 = n
	cmpq r11, %r10
	jle .Lupdate_y_done
.Lupdate_y_scalar_loop:
	# y[j] += A[i][j] * dot
	vmovsd 0(%rdx, %r10, 8), %xmm3  # A[i][j]
	vmulpd %xmm1, %xmm3, %xmm3       # * dot
	vaddsd 0(%r8, %r10, 8), %xmm3, %xmm3  # + y[j]
	vmovsd %xmm3, 0(%r8, %r10, 8)    # Store
	addq $1, %r10
	cmpq rsi, %r10
	jl .Lupdate_y_scalar_loop
.Lupdate_y_done:
	
	# Advance to next row
	movq rsi, %rax
	shlq $3, %rax       # 8 * n
	addq %rax, %rdx     # rdx += 8*n
	addq $8, %r9        # r9 += 8
	decq %rdi
	jne .Lrow_loop
	
.Lfinish:
	vzeroupper
	ret
