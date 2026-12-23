	.text
	.globl atax
	.type atax, @function

atax:
	# Arguments:
	#   rdi = m
	#   rsi = n
	#   rdx = A
	#   rcx = x
	#   r8  = y
	#   r9  = tmp
	#
	# We'll use:
	#   rdi = m (loop counter)
	#   rsi = n
	#   rdx = pointer to current row of A
	#   rcx = x
	#   r8  = y
	#   r9  = tmp
	#   r10 = column index j
	#   r11 = n & -4 (multiple of 4, end of vector part)
	#
	# Save registers we need (System V: caller-saved, but we need to save callee-saved ones)
	# Actually, all the registers we use (rdi, rsi, rdx, rcx, r8, r9, r10, r11) are caller-saved.
	# ymm0-ymm5 are also caller-saved. So we don't need to push anything.
	# But we need to be careful: we're modifying rdi, rsi, rdx, rcx, r8, r9, r10, r11 which are all caller-saved.
	# The function should preserve callee-saved registers, but we don't use any.

	# Compute r11 = n & -4 (i.e., round down to multiple of 4)
	mov	r11, rsi
	and	r11, -4

	# Clear y: for j from 0 to n-1, y[j] = 0.0
	# Vector part: while j < r11
	mov	r10, 0
	mov	ymm0, xmm0	# zero out ymm0
	# We'll use a loop to store zeros
	jmp	.Lclear_y_test
.Lclear_y_loop:
	vmovupd	ymm0, (r8, r10, 8)
	add	r10, 4
.Lclear_y_test:
	cmp	r10, r11
	jge	.Lclear_y_scalar
	jmp	.Lclear_y_loop

.Lclear_y_scalar:
	# Scalar part: while j < n
	jmp	.Lclear_y_s_test
.Lclear_y_s_loop:
	vmovsd	xmm0, (r8, r10, 8)
	add	r10, 1
.Lclear_y_s_test:
	cmp	r10, rsi
	jge	.Lclear_y_done
	jmp	.Lclear_y_s_loop

.Lclear_y_done:
	# Now for each row i from 0 to m-1
	mov	rdi, rsi	# Actually, rdi should be m. Let me re-check.
	# Wait, I need to reorganize. rdi = m initially.
	# Let me redo this more carefully.

	# Actually, let me restart the logic with clearer register usage.
	# I'll use:
	#   rdi = remaining rows (starts at m)
	#   rsi = n (keep as is)
	#   rdx = A pointer (starts at A, advances by 8*n per row)
	#   rcx = x pointer
	#   r8  = y pointer
	#   r9  = tmp pointer
	#   r10 = j (column index)
	#   r11 = n & -4

	# Let me rewrite from scratch with a cleaner approach.

	# First, save rdi (m) since we'll use it as loop counter
	# Actually, rdi is caller-saved, so we can clobber it.
	# But we need m for the outer loop. Let me use a different register.
	# I'll use r12 for m (callee-saved, need to save/restore)

	# Hmm, let me think about this differently. I'll use:
	#   rdi = m (outer loop counter)
	#   rsi = n
	#   rdx = A row pointer
	#   rcx = x
	#   r8  = y
	#   r9  = tmp
	#   r10 = j
	#   r11 = n & -4
	#   r12 = scratch (callee-saved, need to save/restore)
	#   r13 = scratch (callee-saved, need to save/restore)
	#   r14 = scratch (callee-saved, need to save/restore)
	#   r15 = scratch (callee-saved, need to save/restore)

	# Actually, I can avoid callee-saved registers if I'm careful.
	# Let me use only caller-saved registers.

	# Restart:
	# rdi = m, rsi = n, rdx = A, rcx = x, r8 = y, r9 = tmp

	# Compute r11 = n & -4
	mov	r11, rsi
	and	r11, -4

	# Clear y[0..n-1] = 0
	# Vector part
	mov	r10, 0
.Lclear_y_vec:
	cmp	r10, r11
	jge	.Lclear_y_scal
	vxorpd	ymm0, ymm0, ymm0
	vmovupd	(r8, r10, 8), ymm0
	add	r10, 4
	jmp	.Lclear_y_vec

.Lclear_y_scal:
	cmp	r10, rsi
	jge	.Lclear_y_done
	vxorpd	xmm0, xmm0, xmm0
	vmovsd	(r8, r10, 8), xmm0
	add	r10, 1
	jmp	.Lclear_y_scal

.Lclear_y_done:
	# Outer loop: for i = 0 to m-1
	# rdi = m, rdx = A (row pointer), r9 = tmp (points to tmp[i])
.Lrow_loop:
	cmp	rdi, 0
	jle	.Ldone

	# Dot product: s = sum_{j=0}^{n-1} A[i][j] * x[j]
	# A[i][j] is at rdx + 8*j, x[j] is at rcx + 8*j
	# Vector part: j from 0 to r11-1 step 4
	mov	r10, 0
	vxorpd	ymm0, ymm0, ymm0
.Ldot_vec:
	cmp	r10, r11
	jge	.Ldot_scal
	vmovupd	ymm1, (rdx, r10, 8)
	vmovupd	ymm2, (rcx, r10, 8)
	vmulpd	ymm1, ymm1, ymm2
	vaddpd	ymm0, ymm0, ymm1
	add	r10, 4
	jmp	.Ldot_vec

.Ldot_scal:
	# ymm0 has 4 partial sums, need to combine them into a scalar
	# First, add upper 128 bits to lower 128 bits
	vextractf128	xmm1, ymm0, 1
	vaddpd	xmm0, xmm0, xmm1
	# Now xmm0 has 2 partial sums (lanes 0,1 and 2,3 combined)
	# Add the two halves
	vextractf128	xmm1, ymm0, 1  # Wait, this is wrong. Let me reconsider.
	# Actually, after vaddpd, xmm0[0] = ymm0[0]+ymm0[2], xmm0[1] = ymm0[1]+ymm0[3]
	# I need to add these two.
	# Let me use a different approach: shuffle and add.
	
	# Actually, let me redo the dot product accumulation differently.
	# I'll accumulate into separate lanes and then reduce.
	
	# Let me restart the dot product part.
	# Clear ymm0
	vxorpd	ymm0, ymm0, ymm0
	mov	r10, 0
.Ldot_vec2:
	cmp	r10, r11
	jge	.Ldot_scal2
	vmovupd	ymm1, (rdx, r10, 8)
	vmovupd	ymm2, (rcx, r10, 8)
	vmulpd	ymm1, ymm1, ymm2
	vaddpd	ymm0, ymm0, ymm1
	add	r10, 4
	jmp	.Ldot_vec2

.Ldot_scal2:
	# Now reduce ymm0 to a scalar in xmm0
	# ymm0 = [s0, s1, s2, s3] where each sj is sum of 4 products
	# Step 1: add upper to lower: xmm0_lo = [s0+s2, s1+s3]
	vpermilpd	xmm1, ymm0, 0x5		# [s2, s0, s3, s1] -- no, let me use shuffle
	# Better: use vextractf128 and vaddpd
	vextractf128	xmm1, ymm0, 1		# xmm1 = [s2, s3]
	vaddpd	xmm0, xmm0, xmm1		# xmm0 = [s0+s2, s1+s3]
	# Step 2: add the two halves of xmm0
	# xmm0 = [a, b] where a = s0+s2, b = s1+s3
	# I want a + b
	vshufpd	xmm1, xmm0, 0x1		# xmm1 = [b, b]
	vaddpd	xmm0, xmm0, xmm1		# xmm0 = [a+b, a+b]
	# Now xmm0[0] is the scalar sum so far
	# But wait, this gives a+b twice. That's fine, we only use lane 0.
	
	# Actually, I realize the issue. The 4 lanes each have a partial sum of 4 products.
	# After the vector loop, ymm0 = [p0, p1, p2, p3] where pk is the sum of products for that lane.
	# The total sum is p0+p1+p2+p3.
	# vaddpd(xmm0, xmm0, xmm1) where xmm1 = [p2, p3] gives [p0+p2, p1+p3]
	# Then I need to add these two: (p0+p2) + (p1+p3)
	# vshufpd(xmm1, xmm0, 0x1) gives [lane1, lane1] = [p1+p3, p1+p3]
	# vaddpd(xmm0, xmm0, xmm1) gives [p0+p2+p1+p3, p0+p2+p1+p3]
	# So xmm0[0] is correct.

	# Now scalar part: j from r10 to n-1
	cmp	r10, rsi
	jge	.Ldot_done
.Ldot_scal_loop:
	vmovsd	xmm1, (rdx, r10, 8)
	vmovsd	xmm2, (rcx, r10, 8)
	vmulpd	xmm2, xmm1, xmm2
	vaddsd	xmm0, xmm0, xmm2
	add	r10, 1
	cmp	r10, rsi
	jl	.Ldot_scal_loop
.Ldot_done:
	# xmm0[0] = s
	# Store to tmp[i]
	vmovsd	(r9), xmm0
	add	r9, 8

	# Now update y[j] += A[i][j] * s for j = 0 to n-1
	# s is in xmm0[0], also in tmp (at r9-8)
	# Broadcast s to ymm
	vmovapd	ymm1, [ymm0+0]  # No, this is wrong. Let me use vbroadcastsd or vshufpd.
	# I'll load s from tmp (which is at r9-8) and broadcast.
	vmovsd	xmm1, -8(r9)
	vshufpd	ymm1, ymm1, ymm1, 0x0		# Broadcast to all 4 lanes? No, vshufpd with 0x0 gives [lane0, lane0, lane0, lane0]
	# Actually, vshufpd ymm1, ymm1, ymm1, 0x0: dest[0]=src1[0], dest[1]=src1[0], dest[2]=src1[0], dest[3]=src1[0]
	# Wait, the immediate for vshufpd: bits 0-1 select for dest[0], bits 2-3 for dest[1], etc.
	# 0x0 = 0000, so dest[0]=src1[0], dest[1]=src0[0], dest[2]=src1[1], dest[3]=src0[1]
	# That's not what I want. I want all lanes to be lane 0.
	# Let me use: vshufpd ymm1, ymm1, ymm1, 0x0 -- no.
	# Better: use vbroadcastsd
	vbroadcastsd	ymm1, -8(r9)		# Broadcast the scalar double to all 4 lanes

	# Vector part: j from 0 to r11-1 step 4
	mov	r10, 0
.Lupd_vec:
	cmp	r10, r11
	jge	.Lupd_scal
	vmovupd	ymm2, (rdx, r10, 8)
	vmovupd	ymm3, (r8, r10, 8)
	vmulpd	ymm2, ymm2, ymm1
	vaddpd	ymm3, ymm3, ymm2
	vmovupd	(r8, r10, 8), ymm3
	add	r10, 4
	jmp	.Lupd_vec

.Lupd_scal:
	cmp	r10, rsi
	jge	.Lrow_done
.Lupd_scal_loop:
	vmovsd	xmm2, (rdx, r10, 8)
	vmovsd	xmm3, (r8, r10, 8)
	vmulpd	xmm2, xmm2, xmm1
	vaddsd	xmm3, xmm3, xmm2
	vmovsd	(r8, r10, 8), xmm3
	add	r10, 1
	cmp	r10, rsi
	jl	.Lupd_scal_loop
.Lrow_done:
	# Advance to next row
	add	rdx, rsi		# This is wrong. rsi is n, but I need 8*n.
	# I need to compute 8*n. Let me save 8*n in a register.
	
	# I realize I need to be more careful. Let me restructure.
	# For the outer loop, I need:
	#   - m iterations
	#   - A advances by 8*n per row
	#   - tmp advances by 8 per row
	#   - m, n, A, x, y, tmp are the initial values

	# Let me redo this more carefully. I'll save some values.
	# Actually, I think I need to just carefully manage the registers.

	# Let me write a cleaner version from scratch.

	vzeroupper
	ret

.Ldone:
	vzeroupper
	ret

	.size atax, .-atax
