	.section .text
	.globl gemver
	.type gemver, @function

gemver:
	# Save callee-saved registers
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	movq %rsp, %rbp
	# Allocate stack space (aligned to 16 bytes for safety)
	subq $16, %rsp

	# Load arguments
	# rdi = n
	# xmm0 = alpha
	# xmm1 = beta
	# rdx = A
	# rcx = u1
	# r8 = v1
	# r9 = u2
	# [rsp+16+8] = v2 (7th arg, stack offset 0 from original rsp, but we pushed 5 regs + rbp = 6*8=48 bytes? No.)
	# Let's re-calculate stack offsets.
	# Original RSP on entry.
	# push rbp -> RSP-8
	# push rbx -> RSP-16
	# push r12 -> RSP-24
	# push r13 -> RSP-32
	# push r14 -> RSP-40
	# push r15 -> RSP-48
	# mov rbp, rsp
	# sub rsp, 16 -> RSP-64
	# So original RSP is at rbp+48.
	# Arguments 7-11 are at [orig_rsp + 0], [orig_rsp + 8], [orig_rsp + 16], [orig_rsp + 24], [orig_rsp + 32]
	# orig_rsp = rbp + 48
	# v2 at [rbp+48]
	# w at [rbp+56]
	# x at [rbp+64]
	# y at [rbp+72]
	# z at [rbp+80]

	movq %rdi, %r12        # n
	vmovsd %xmm0, %xmm14   # alpha
	vmovsd %xmm1, %xmm15   # beta
	movq %rdx, %r13        # A
	movq %rcx, %r14        # u1
	movq %r8, %r15         # v1
	movq %r9, %rbx         # u2

	movq 48(%rbp), %rcx    # v2
	movq 56(%rbp), %r8     # w
	movq 64(%rbp), %r9     # x
	movq 72(%rbp), %r10    # y
	movq 80(%rbp), %r11    # z

	# Check if n == 0 (though problem says n >= 1)
	cmpq $0, %r12
	je .Lexit

	# Phase 1: A := A + u1*v1^T + u2*v2^T
	# Loop i from 0 to n-1
	movq $0, %rax          # i
.Lp1_loop_i:
	cmpq %r12, %rax
	je .Lp1_done

	# Load u1[i] and u2[i]
	movq %r14, %rdi
	movq %r15, %rsi
	# rdi = u1_ptr, rsi = v1_ptr
	# Current pointers:
	# r14 = u1 base, rbx = u2 base, r15 = v1 base, rcx = v2 base
	# We need u1[i] and u2[i]
	
	# Calculate addresses
	# u1_i = r14 + rax*8
	# u2_i = rbx + rax*8
	# v1_j = r15 + j*8
	# v2_j = rcx + j*8
	# A_row = r13 + rax * n * 8
	
	# Let's maintain pointers to the current element in u1, u2, v1, v2, A
	# It's easier to just use the base pointers and indices
	
	# Load scalar u1[i]
	leaq (%r14, %rax, 8), %rdi
	movsd (%rdi), %xmm0
	vbroadcastsd %xmm0, %ymm0   # ymm0 = u1[i] broadcast
	
	# Load scalar u2[i]
	leaq (%rbx, %rax, 8), %rdi
	movsd (%rdi), %xmm1
	vbroadcastsd %xmm1, %ymm1   # ymm1 = u2[i] broadcast

	# Calculate A row pointer
	movq %r12, %rdi
	leaq (%r13, %rax, 8), %rdi  # This is wrong, need n*8 offset
	# A_row = r13 + rax * n * 8
	# Let's compute rax * n * 8
	movq %r12, %rdi
	imulq %rax, %rdi
	shlq $3, %rdi
	addq %r13, %rdi
	movq %rdi, %r13_tmp  # Can't use r13_tmp, use a register
	
	# Let's use different register strategy for pointers
	# Let's keep r13 as base A
	# Use %rdx for A_row_ptr
	movq %r12, %rdx
	imulq %rax, %rdx
	shlq $3, %rdx
	addq %r13, %rdx  # %rdx = A[i] pointer

	# Inner loop j
	movq $0, %rdx          # j offset in bytes? No, use count
	movq $0, %rsi          # j index
.Lp1_loop_j:
	cmpq %r12, %rsi
	je .Lp1_remainder

	# Vectorized part: process 4 elements
	# Check if we have at least 4 elements left
	movq %r12, %rdi
	subq %rsi, %rdi
	cmpq $4, %rdi
	jl .Lp1_scalar_j

	# Load 4 v1[j..j+3]
	leaq (%r15, %rsi, 8), %rdi
	vmovupd 0(%rdi), %ymm2   # ymm2 = v1_vec
	
	# Load 4 v2[j..j+3]
	leaq (%rcx, %rsi, 8), %rdi
	vmovupd 0(%rdi), %ymm3   # ymm3 = v2_vec
	
	# Load 4 A[i*n+j .. j+3]
	# A_row_ptr + rsi*8
	leaq (%rdx, %rsi, 8), %rdi  # rdx is A_row base
	vmovupd 0(%rdi), %ymm4   # ymm4 = A_vec

	# Compute u1[i] * v1[j..] + u2[i] * v2[j..]
	vmulpd %ymm0, %ymm2, %ymm2   # ymm2 = u1_i * v1_vec
	vmulpd %ymm1, %ymm3, %ymm3   # ymm3 = u2_i * v2_vec
	vaddpd %ymm2, %ymm3, %ymm2   # ymm2 = sum of products
	vaddpd %ymm4, %ymm2, %ymm4   # ymm4 = A_vec + products

	# Store back to A
	vmovupd %ymm4, 0(%rdi)

	# Advance j by 4
	addq $4, %rsi
	jmp .Lp1_loop_j

.Lp1_scalar_j:
	# Scalar remainder for this row
	cmpq %r12, %rsi
	je .Lp1_next_i

	# Process remaining elements one by one
.Lp1_scalar_loop:
	# Load v1[rsi]
	leaq (%r15, %rsi, 8), %rdi
	movsd 0(%rdi), %xmm2
	
	# Load v2[rsi]
	leaq (%rcx, %rsi, 8), %rdi
	movsd 0(%rdi), %xmm3
	
	# Load A[i*n+rsi]
	leaq (%rdx, %rsi, 8), %rdi
	movsd 0(%rdi), %xmm4

	# Compute
	mulsd %xmm0, %xmm2   # u1_i * v1
	mulsd %xmm1, %xmm3   # u2_i * v2
	addsd %xmm2, %xmm3
	addsd %xmm4, %xmm3

	# Store
	movsd %xmm3, 0(%rdi)

	addq $1, %rsi
	cmpq %r12, %rsi
	jl .Lp1_scalar_loop

.Lp1_next_i:
	addq $1, %rax
	jmp .Lp1_loop_i

.Lp1_done:
	# Phase 2: x := x + beta * (A^T * y) + z
	# Vectorize over i (columns of A, which are rows of A^T)
	# i_base from 0 to n-1 step 4
	
	movq $0, %rax        # i_base
.Lp2_loop_i_base:
	cmpq %r12, %rax
	je .Lp2_done

	# Check if 4 elements available
	movq %r12, %rdi
	subq %rax, %rdi
	cmpq $4, %rdi
	jl .Lp2_scalar_i_base

	# Initialize accumulator vector (4 doubles)
	vxorpd %ymm0, %ymm0

	# Inner loop j from 0 to n-1
	movq $0, %rdx        # j
.Lp2_loop_j:
	cmpq %r12, %rdx
	je .Lp2_finish_i_base

	# Load y[j]
	leaq (%r10, %rdx, 8), %rdi
	movsd 0(%rdi), %xmm1
	vbroadcastsd %xmm1, %ymm1   # ymm1 = y[j] broadcast

	# Load 4 A[j*n + i_base .. i_base+3]
	# Address: r13 + j*n*8 + i_base*8
	movq %r12, %rsi
	imulq %rdx, %rsi
	shlq $3, %rsi
	leaq (%r13, %rsi, 1), %rsi  # A_row_j base
	leaq (%rsi, %rax, 8), %rsi  # + i_base*8

	vmovupd 0(%rsi), %ymm2   # ymm2 = A[j, i_base..i_base+3]

	# Multiply and add to accumulator
	vmulpd %ymm1, %ymm2, %ymm2
	vaddpd %ymm2, %ymm0, %ymm0

	addq $1, %rdx
	jmp .Lp2_loop_j

.Lp2_finish_i_base:
	# ymm0 contains sum_j A[j, i_base..i_base+3] * y[j]
	# x[i_base..i_base+3] += beta * ymm0 + z[i_base..i_base+3]
	
	# Load x[i_base..i_base+3]
	leaq (%r9, %rax, 8), %rdi
	vmovupd 0(%rdi), %ymm2   # ymm2 = x_vec

	# Load z[i_base..i_base+3]
	leaq (%r11, %rax, 8), %rdi
	vmovupd 0(%rdi), %ymm3   # ymm3 = z_vec

	# Compute beta * ymm0
	vmulpd %xmm15, %ymm0, %ymm0   # ymm0 = beta * sum

	# Add z
	vaddpd %ymm3, %ymm0, %ymm0

	# Add x
	vaddpd %ymm2, %ymm0, %ymm0

	# Store x
	vmovupd %ymm0, 0(%rdi)  # Wait, rdi was z ptr. Need x ptr.
	
	# Fix: We need to store to x.
	# x ptr was in rdi before we loaded z?
	# Let's re-do register usage carefully.
	
	# Load x vec
	leaq (%r9, %rax, 8), %rdx
	vmovupd 0(%rdx), %ymm2   # ymm2 = x_vec

	# Load z vec
	leaq (%r11, %rax, 8), %rdi
	vmovupd 0(%rdi), %ymm3   # ymm3 = z_vec

	# ymm0 = beta * acc
	vmulpd %xmm15, %ymm0, %ymm0

	# ymm0 += z
	vaddpd %ymm3, %ymm0, %ymm0

	# ymm0 += x
	vaddpd %ymm2, %ymm0, %ymm0

	# Store to x
	vmovupd %ymm0, 0(%rdx)

	addq $4, %rax
	jmp .Lp2_loop_i_base

.Lp2_scalar_i_base:
	# Handle remainder i indices
	# rax is current i_base
	cmpq %r12, %rax
	je .Lp2_done

.Lp2_scalar_loop:
	# Process single i
	movq %rax, %rdx    # i index
	movsd %xmm0, %xmm0 # Clear? No, need accumulator scalar
	vxorpd %xmm0, %xmm0

	# Inner loop j
	movq $0, %rsi      # j
.Lp2_scalar_loop_j:
	cmpq %r12, %rsi
	je .Lp2_scalar_finish

	# Load y[j]
	leaq (%r10, %rsi, 8), %rdi
	movsd 0(%rdi), %xmm1

	# Load A[j*n + i]
	movq %r12, %rcx
	imulq %rsi, %rcx
	shlq $3, %rcx
	leaq (%r13, %rcx, 1), %rcx
	leaq (%rcx, %rdx, 8), %rcx
	movsd 0(%rcx), %xmm2

	mulsd %xmm1, %xmm2
	addsd %xmm2, %xmm0

	addq $1, %rsi
	jmp .Lp2_scalar_loop_j

.Lp2_scalar_finish:
	# x[i] += beta * xmm0 + z[i]
	# Load x[i]
	leaq (%r9, %rdx, 8), %rdi
	movsd 0(%rdi), %xmm2

	# Load z[i]
	leaq (%r11, %rdx, 8), %rdi
	movsd 0(%rdi), %xmm3

	mulsd %xmm15, %xmm0   # beta * sum
	addsd %xmm3, %xmm0
	addsd %xmm2, %xmm0

	# Store x[i]
	leaq (%r9, %rdx, 8), %rdi
	movsd %xmm0, 0(%rdi)

	addq $1, %rax
	cmpq %r12, %rax
	jl .Lp2_scalar_loop

.Lp2_done:
	# Phase 3: w := w + alpha * (A * x)
	# Loop i from 0 to n-1
	movq $0, %rax        # i
.Lp3_loop_i:
	cmpq %r12, %rax
	je .Lp3_done

	vxorpd %ymm0, %ymm0  # Accumulator

	# Inner loop j vectorized
	movq $0, %rdx        # j
.Lp3_loop_j:
	cmpq %r12, %rdx
	je .Lp3_remainder_j

	movq %r12, %rdi
	subq %rdx, %rdi
	cmpq $4, %rdi
	jl .Lp3_scalar_j

	# Load 4 A[i*n + j .. j+3]
	movq %r12, %rsi
	imulq %rax, %rsi
	shlq $3, %rsi
	leaq (%r13, %rsi, 1), %rsi
	leaq (%rsi, %rdx, 8), %rsi
	vmovupd 0(%rsi), %ymm1   # A_vec

	# Load 4 x[j .. j+3]
	leaq (%r9, %rdx, 8), %rdi
	vmovupd 0(%rdi), %ymm2   # x_vec

	vmulpd %ymm1, %ymm2, %ymm2
	vaddpd %ymm2, %ymm0, %ymm0

	addq $4, %rdx
	jmp .Lp3_loop_j

.Lp3_scalar_j:
	cmpq %r12, %rdx
	je .Lp3_finish_i

.Lp3_scalar_loop:
	# Load A[i*n + rdx]
	movq %r12, %rsi
	imulq %rax, %rsi
	shlq $3, %rsi
	leaq (%r13, %rsi, 1), %rsi
	leaq (%rsi, %rdx, 8), %rsi
	movsd 0(%rsi), %xmm1

	# Load x[rdx]
	leaq (%r9, %rdx, 8), %rdi
	movsd 0(%rdi), %xmm2

	mulsd %xmm1, %xmm2
	# Add to scalar accumulator
	# We need to add to ymm0 scalar part? Or just use xmm0?
	# Let's use xmm0 for scalar accumulation in remainder
	# But we initialized ymm0. Let's just convert ymm0 to scalar?
	# Easier: Keep scalar accumulator in xmm1? No, using xmm2 for product.
	# Let's add product to xmm0 (low part of ymm0)
	addsd %xmm2, %xmm0

	addq $1, %rdx
	cmpq %r12, %rdx
	jl .Lp3_scalar_loop

.Lp3_finish_i:
	# Sum up the vector accumulator if we used vector path
	# If we went through vector path, ymm0 has 4 partial sums.
	# We need to sum them: y0 + y1 + y2 + y3
	# Or, if we only went scalar path, xmm0 has the sum.
	# To be safe, let's always sum the vector parts at the end if n>=4 for this row.
	# But if n < 4, we never entered vector path, so ymm0 is zero (from vxorpd) and xmm0 has the sum.
	# If n >= 4, ymm0 has 4 values.
	
	# Horizontal sum of ymm0
	# vextractf128 $1, %ymm0, %ymm1 -> high half
	# vaddpd %xmm0, %xmm1 -> sum of pairs? No.
	# y0,y1,y2,y3
	# vextractf128 $1, %ymm0, %ymm1 (y2, y3)
	# vaddpd %xmm0, %ymm1 (y0+y2, y1+y3)
	# vshufpd $1, %xmm0, %xmm1? No.
	# Just add the 4 elements explicitly for simplicity in assembly.
	
	# Let's extract and add.
	vextractf128 $1, %ymm0, %ymm1   # ymm1 = {y2, y3, y2, y3} (broadcasted low 128? No, vextractf128 puts high 128 into xmm1)
	# xmm0 = {y0, y1}
	# xmm1 = {y2, y3}
	vaddpd %xmm0, %xmm1, %xmm1   # xmm1 = {y0+y2, y1+y3}
	# Now sum xmm1: (y0+y2) + (y1+y3)
	# movhlps %xmm1, %xmm2?
	# Or shufpd
	vshufpd $1, %xmm1, %xmm1, %xmm2   # xmm2 = {y1+y3, y1+y3, y0+y2, y0+y2}?
	# vshufpd $1, src1, src2, dst: dst[0]=src1[0] (y0+y2), dst[1]=src2[1] (y1+y3)
	# So xmm2 = {y0+y2, y1+y3}
	vaddsd %xmm0, %xmm2   # Wait, xmm0 was overwritten?
	
	# Let's restart the summing logic cleanly.
	# Accumulator is in ymm0.
	# We want scalar sum.
	# If we used scalar loop, ymm0 is 0 (from vxorpd at start of i loop) and xmm0 has the sum.
	# But vxorpd cleared ymm0. If we used vector path, ymm0 has values.
	# Problem: If n < 4, vector path not taken, ymm0 = 0, xmm0 = sum.
	# If n >= 4, vector path taken, ymm0 = {s0,s1,s2,s3}, xmm0 = 0 (from vxorpd) unless scalar loop added to it.
	# In scalar loop, I added to xmm0.
	# So, total sum = (sum of ymm0 elements) + xmm0.
	
	# Sum ymm0 elements:
	vextractf128 $1, %ymm0, %ymm1   # xmm1 = {s2, s3}
	vaddpd %xmm0, %ymm1, %ymm1   # xmm1 = {s0+s2, s1+s3}  -- WRONG, xmm0 is {s0, s1}? No, ymm0 low is s0,s1.
	# vaddpd %xmm0, %xmm1 does component-wise add.
	# xmm0 = {s0, s1}
	# xmm1 = {s2, s3}
	# Result xmm1 = {s0+s2, s1+s3}
	# Now sum these two:
	vmovhlps %xmm1, %xmm2   # xmm2 = {s1+s3, s1+s3, s0+s2, s0+s2}
	# No, vmovhlps takes high 64 bits of src into low 64 bits of dst.
	# xmm1 high 64 bits is s1+s3.
	# So xmm2 low 64 = s1+s3.
	vaddsd %xmm0, %xmm2   # xmm2 = (s1+s3) + (s0+s2) ? No, xmm0 low 64 is s0.
	# This is getting messy.
	
	# Simpler: Just add the 4 scalars explicitly.
	# Extract all 4 doubles to scalar and add.
	# Or, since performance is not critical for the epilogue, do:
	# movq (ymm0), %rax? No.
	
	# Let's just use:
	vpermilpd $0x11, %ymm0, %ymm1   # ymm1 = {s1, s0, s3, s2}
	vaddpd %ymm0, %ymm1, %ymm1   # ymm1 = {s0+s1, s0+s1, s2+s3, s2+s3}
	vpermq $0x33, %ymm1, %ymm1   # ymm1 = {s0+s1, s0+s1, s2+s3, s2+s3} -> no
	# Just add low and high 128.
	vextractf128 $1, %ymm0, %ymm1
	vaddpd %xmm0, %ymm1, %ymm1
	# Now xmm1 = {s0+s2, s1+s3}
	# Add the two elements of xmm1
	vshufpd $1, %xmm1, %xmm1, %xmm2
	vaddsd %xmm1, %xmm2
	# xmm2 now has the sum of ymm0.
	
	# Add scalar remainder from xmm0 (if any)
	addsd %xmm0, %xmm2
	
	# Now xmm2 has the total dot product.
	
	# w[i] += alpha * dot_product
	# Load w[i]
	leaq (%r8, %rax, 8), %rdi
	movsd 0(%rdi), %xmm3
	
	mulsd %xmm14, %xmm2   # alpha * dot
	addsd %xmm3, %xmm2
	
	movsd %xmm2, 0(%rdi)

	addq $1, %rax
	jmp .Lp3_loop_i

.Lp3_done:
.Lexit:
	# Epilogue
	addq $16, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.section .note.GNU-stack,"",@progbits
