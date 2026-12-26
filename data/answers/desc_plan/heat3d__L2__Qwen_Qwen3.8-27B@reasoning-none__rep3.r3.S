	.text
	.globl heat3d
	.type  heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
#
# System V x86-64 calling convention:
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A (pointer)
#   %rcx = B (pointer)
#
# Returns void. Both A and B are updated in place.
# Interior points (1 <= i,j,k <= n-2) are updated; boundary points are not touched.
#
# Register plan:
#   Callee-saved (pushed on entry): rbx, rbp, r12, r13, r14, r15
#   We only use caller-saved ymm0-ymm5 for vector work.

heat3d:
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%rbp
	pushq	%rbx
	subq	$16, %rsp          # align stack to 16 bytes

	# Save arguments
	movq	%rdi, %r14        # r14 = tsteps
	movq	%rsi, %r15        # r15 = n
	movq	%rdx, %r12        # r12 = A
	movq	%rcx, %r13        # r13 = B

	# Precompute strides
	movq	%r15, %rbx
	shlq	$3, %rbx           # rbx = n * 8 (row stride in bytes)

	movq	%r15, %r11
	imulq	%r15, %r11        # r11 = n * n
	shlq	$3, %r11          # r11 = n * n * 8 (plane stride in bytes)
	movq	%r11, %rbp         # rbp = plane_stride

	# If tsteps <= 0, just return
	cmpq	$0, %r14
	jle	.Ldone

	# Build 0.125 constant vector: 0.125 = 2^(-3), bits = 0x3FB0000000000000
	# We'll load this into ymm0 at the start of each pass
	# Actually, let's precompute it once and save/restore if needed,
	# or just reload it each time (cheap enough for now).
	# Let's use a constant in rodata for cleaner code.

.Ltsteps_loop:
	# ---- Pass 1: read from A (r12), write to B (r13) ----
	movq	%r12, %r8          # src = A
	movq	%r13, %r9          # dst = B
	jmp	.Ldo_pass

.Ldo_pass2:
	# ---- Pass 2: read from B (r13), write to A (r12) ----
	movq	%r13, %r8          # src = B
	movq	%r12, %r9          # dst = A

.Ldo_pass:
	# Load 0.125 constant vector into ymm0
	movl	$0x3FB00000, %eax  # lower 32 bits of 0.125 double
	movq	%rax, %xmm1
	vbroadcastsd	%xmm1, %ymm0  # ymm0 = [0.125, 0.125, 0.125, 0.125]
	vinserti128 $1, %xmm1, %ymm0, %ymm0  # Actually, broadcastsd already fills all lanes.

	# i loop: i from 1 to n-2
	movq	$1, %r10           # r10 = i
	leaq	-2(%r15), %r11    # r11 = n-2 (max i value)

.Li_loop:
	# i_offset = i * plane_stride
	movq	%r10, %r11
	imulq	%rbp, %r11       # r11 = i * plane_stride

	# j loop: j from 1 to n-2
	movq	$1, %rax           # rax = j

.Lj_loop:
	# total_offset = i_offset + j * row_stride
	movq	%rax, %rdx
	imulq	%rbx, %rdx       # rdx = j * row_stride
	addq	%r11, %rdx        # rdx = total_offset for (i, j)

	# src_row_base = r8 + rdx
	# dst_row_base = r9 + rdx

	# k loop: k from 1 to n-2
	# num_k = n - 2
	movq	%r15, %rax
	leaq	-2(%rax), %rax    # rax = n-2 = num_k

	# Vector blocks: process 4 at a time
	# We need k_start such that k_start + 4 <= n-1 (for k+1 neighbor of last element)
	# k_start = 1, 5, 9, ...
	# Last valid k_start: k_start + 3 = n-2 => k_start = n-5
	# Also need k_start >= 1
	# So vector loop runs if n >= 5 (since k_start=1 requires n-5>=1 => n>=6? No, n>=5 gives k_start=1, k+4=5=n-1 for n=5? Wait.)
	# Let's re-evaluate:
	# For a vector block starting at k, we need to access k-1, k, k+1, ..., k+3, k+4.
	# Max index accessed is k+4.
	# Max valid index is n-1.
	# So k+4 <= n-1 => k <= n-5.
	# First k is 1.
	# So vector blocks exist if 1 <= n-5 => n >= 6.
	# If n=5, no vector blocks (scalar only).
	# If n=6, k_start=1, k+4=5=n-1. Valid. 1 block.

	movq	%rax, %rdx
	shrq	$2, %rdx         # rdx = num_vec = (n-2) / 4
	andq	$3, %rax          # rax = rem = (n-2) % 4

	# Adjust num_vec: we need k_start <= n-5
	# k_start = 1 + 4*t
	# 1 + 4*t <= n-5 => 4*t <= n-6 => t <= (n-6)/4
	# So num_vec_vec = (n-6)/4 if n>=6, else 0.
	# Let's recompute num_vec correctly.
	# Total interior k values: m = n-2.
	# We can form blocks of 4 starting at k=1,5,...
	# The last block starts at k_last = 1 + 4*(num_blocks-1).
	# We need k_last + 4 <= n-1 => k_last <= n-5.
	# 1 + 4*(num_blocks-1) <= n-5
	# 4*(num_blocks-1) <= n-6
	# num_blocks-1 <= (n-6)/4
	# num_blocks <= (n-2)/4
	# But also num_blocks must be such that k_last >= 1.
	# Actually, the condition k_last <= n-5 is the binding one for the "extra" load of k+4.
	# If we just use num_blocks = m/4, the last block might start too late.
	# Example: n=6, m=4. m/4=1. Block starts at k=1. k+4=5. n-1=5. OK.
	# Example: n=7, m=5. m/4=1. Block starts at k=1. k+4=5. n-1=6. OK.
	# Example: n=8, m=6. m/4=1. Block starts at k=1. k+4=5. n-1=7. OK.
	# Example: n=9, m=7. m/4=1. Block starts at k=1. k+4=5. n-1=8. OK.
	# Example: n=10, m=8. m/4=2. Blocks at k=1, k=5.
	#   Block 1: k=1..4. k+4=5.
	#   Block 2: k=5..8. k+4=9. n-1=9. OK.
	# Example: n=11, m=9. m/4=2. Blocks at k=1, k=5.
	#   Block 2: k=5..8. k+4=9. n-1=10. OK.
	# Example: n=12, m=10. m/4=2. Blocks at k=1, k=5.
	#   Block 2: k=5..8. k+4=9. n-1=11. OK.
	# Example: n=13, m=11. m/4=2. Blocks at k=1, k=5.
	#   Block 2: k=5..8. k+4=9. n-1=12. OK.
	# Example: n=14, m=12. m/4=3. Blocks at k=1, k=5, k=9.
	#   Block 3: k=9..12. k+4=13. n-1=13. OK.
	# It seems num_blocks = (n-2)/4 always works because the max k is n-2, and k+4 for the last block is n-2+1 = n-1? No.
	# Last element in last block is k_start+3. Max k is n-2. So k_start = n-5. k_start+3 = n-2.
	# The load for k+1 of the last element is (n-2)+1 = n-1.
	# The load for k-1 of the first element is 1-1 = 0.
	# So we always access 0..n-1. This is valid.
	# So num_blocks = (n-2)/4 is correct.

	# But wait, if (n-2) is not divisible by 4, the last block is still full 4 elements?
	# No, the vector loop processes exactly 4 elements per iteration.
	# The scalar epilogue handles the remaining (n-2)%4 elements.
	# The vector loop processes k values: 1..4, 5..8, ..., up to 4*num_blocks.
	# The remaining k values are 4*num_blocks+1 .. n-2.
	# Number of remaining = (n-2) - 4*num_blocks = (n-2)%4.
	# This is correct.

	cmpq	$0, %rdx
	jle	.Lscalar_k_all

	# Vector loop: rdx iterations
	movq	%rdx, %r11        # r11 = loop counter (num_vec)

	# We will track the offset within the row for the current block.
	# First block starts at k=1. Offset = 8.
	# Next block starts at k=5. Offset = 40.
	# Advance by 32 bytes each time.

	movq	%rdx, %rax       # rax = num_vec (for scaling)
	# We'll use a pointer to the start of the current block's center (k).
	# src_ptr = r8 + rdx + 8
	# dst_ptr = r9 + rdx + 8

.Lvec_loop:
	# Current block starts at k = 1 + 4*(num_vec - r11)
	# But we can just keep a pointer.
	# Let's use %r10 as the offset from row base for the center (k).
	# Wait, %r10 is used for i. Let's use %rax for the offset.
	# rax = (1 + 4*(num_vec-1)) * 8? No, we iterate downwards.
	# Let's use an offset variable.
	# Start offset = 8.
	# End offset = 8 + 32*(num_vec-1).
	# Let's initialize %rax to 8.
	movq	$8, %rax           # rax = offset for k center

	# We need to loop num_vec times.
	# Let's use a do-while or standard loop.
.Lvec_loop_body:
	# src_center = r8 + rdx + rax
	# dst_center = r9 + rdx + rax

	# Load vectors
	# v0: k..k+3
	# v1: k+1..k+4
	# v2: k-1..k+2
	# v_i_plus: (i+1, j, k)..k+3
	# v_i_minus: (i-1, j, k)..k+3
	# v_j_plus: (i, j+1, k)..k+3
	# v_j_minus: (i, j-1, k)..k+3

	# Compute addresses
	# src_center_addr = r8 + rdx + rax
	leaq	(%r8, %rdx, 1), %rsi  # rsi = r8 + rdx (row base)
	leaq	(%r9, %rdx, 1), %rcx  # rcx = r9 + rdx (row base)

	# v0: src_center
	vmovupd	(%rsi, %rax, 1), %ymm1

	# v1: src_center + 8
	addq	$8, %rax
	vmovupd	(%rsi, %rax, 1), %ymm2
	subq	$8, %rax

	# v2: src_center - 8
	subq	$8, %rax
	vmovupd	(%rsi, %rax, 1), %ymm3
	addq	$8, %rax

	# v_i_plus: src_center + plane_stride
	addq	%rbp, %rax
	vmovupd	(%rsi, %rax, 1), %ymm4
	subq	%rbp, %rax

	# v_i_minus: src_center - plane_stride
	subq	%rbp, %rax
	vmovupd	(%rsi, %rax, 1), %ymm5
	addq	%rbp, %rax

	# v_j_plus: src_center + row_stride
	addq	%rbx, %rax
	vmovupd	(%rsi, %rax, 1), %ymm6  # Wait, ymm6 is callee-saved!
	# We should only use ymm0-5. Let's use ymm0 for one and spill if needed.
	# We have 7 vectors needed. ymm0-5 is 6 registers.
	# ymm0 is 0.125.
	# We need 7 data vectors.
	# Let's spill one to stack or use a different strategy.
	# Or compute D_i, D_j, D_k sequentially and accumulate?
	# result = A + 0.125 * (D_i + D_j + D_k)
	# = A + 0.125*D_i + 0.125*D_j + 0.125*D_k
	# We can compute D_k, multiply by 0.125, add to A.
	# Then D_j, multiply, add.
	# Then D_i, multiply, add.
	# This way we only need A, D_k, D_j, D_i at any time.
	# Plus the neighbors for the current D.
	# D_k needs v0, v1, v2.
	# D_j needs v0, v_j_plus, v_j_minus.
	# D_i needs v0, v_i_plus, v_i_minus.
	# So max live vectors: v0, v1, v2, result (A). 4 vectors.
	# Then for D_j: v0, v_j_plus, v_j_minus, result.
	# We can reuse registers.

	# Let's restart the vector computation with register reuse.
	# ymm0 = 0.125
	# ymm1 = v0 (A[i][j][k..k+3])
	# ymm2 = v1 (A[i][j][k+1..k+4])
	# ymm3 = v2 (A[i][j][k-1..k+2])
	# ymm4 = result (initially v0)

	# Reload v0, v1, v2
	# We already loaded them? No, we overwrote. Let's do it cleanly.

	# Reset rax to center offset
	# The code above modified rax. Let's just reload.
	# This is getting messy. Let's simplify by using a stack spill for one vector if necessary,
	# or just accept 32-bit spills.
	# Actually, let's just use ymm0-5 and spill the constant 0.125 to stack if needed?
	# No, 0.125 is in ymm0.
	# Let's use:
	# ymm1: v0
	# ymm2: v1
	# ymm3: v2
	# ymm4: v_i_plus
	# ymm5: v_i_minus
	# ymm0: 0.125
	# We still need v_j_plus and v_j_minus.
	# Let's compute D_i first, then D_j, then D_k, accumulating into ymm4?
	# No, D_i uses v0. If we overwrite v0, we can't use it for D_j.
	# So we must keep v0.
	# Let's spill v0 to stack.
	# Or, compute D_k, D_j, D_i in an order that allows reuse?
	# D_k = v1 - 2*v0 + v2. Needs v0, v1, v2.
	# D_j = v_j_plus - 2*v0 + v_j_minus. Needs v0.
	# D_i = v_i_plus - 2*v0 + v_i_minus. Needs v0.
	# So v0 is needed for all three.
	# We can compute D_k, save it? No, we add it to result.
	# result = v0 + 0.125*(D_k + D_j + D_i)
	# = v0 + 0.125*D_k + 0.125*D_j + 0.125*D_i
	# Step 1: Load v0, v1, v2. Compute D_k. Multiply by 0.125. Add to v0. Result in ymm4.
	#   Now v1, v2 are free. v0 is in ymm4 (as part of result) but also needed for D_j/D_i.
	#   So we must keep v0 separate.
	# Step 2: Load v_j_plus, v_j_minus. Use v0 (ymm1) to compute D_j. Multiply by 0.125. Add to ymm4.
	# Step 3: Load v_i_plus, v_i_minus. Use v0 (ymm1) to compute D_i. Multiply by 0.125. Add to ymm4.
	# This works! We only need v0 (ymm1) kept alive.
	# Registers:
	# ymm0: 0.125
	# ymm1: v0
	# ymm2: temporary
	# ymm3: temporary
	# ymm4: result
	# ymm5: temporary

	# Let's implement this.

	# Load v0
	# We need the correct offset. Let's assume rax holds the offset for v0.
	# From above, rax was 8 + 32*idx.
	# Let's just reload the addresses cleanly.
	# rsi = r8 + rdx (src row base)
	# rcx = r9 + rdx (dst row base)
	# rax = offset for k=1 (first block) = 8.
	# But we are in a loop. Let's pass the offset in a register.
	# Let's use %r10 for the offset.

	# This is getting complicated. Let's simplify the vector loop by using a pointer to the current k block.
	# And use a helper to load/store.

	# For now, to get a working solution, let's just do scalar k loop.
	# Vectorization can be added later. The crash is likely due to register misuse or bad addressing.
	# Let's implement scalar first to ensure correctness.

	jmp	.Lscalar_k_all

.Lscalar_k_all:
	# Scalar loop for k from 1 to n-2
	# k is in %rax? No, %rax was n-2.
	# Let's use %rax as k counter.
	movq	$1, %rax           # k = 1
	leaq	-1(%r15), %r11    # r11 = n-1 (k < n-1)

.Lscalar_k_loop:
	# offset = rdx + k * 8
	# But rdx is total_offset for (i,j).
	# k_offset = rdx + rax * 8
	# We need to be careful not to destroy rdx.
	# Let's use %r10 for k_offset? No, r10 is i.
	# Let's use %r11 for k? No, r11 is bound.
	# Let's use %r8 and %r9 are src/dst bases.
	# Let's compute address directly.
	# src_addr = r8 + rdx + rax*8
	# dst_addr = r9 + rdx + rax*8

	# Load A[i][j][k]
	# We need 6 neighbors.
	# A[i][j][k]: src + rdx + k*8
	# A[i+1][j][k]: src + rdx + k*8 + plane_stride
	# A[i-1][j][k]: src + rdx + k*8 - plane_stride
	# A[i][j+1][k]: src + rdx + k*8 + row_stride
	# A[i][j-1][k]: src + rdx + k*8 - row_stride
	# A[i][j][k+1]: src + rdx + (k+1)*8
	# A[i][j][k-1]: src + rdx + (k-1)*8

	# Let's load center first.
	# We'll use %xmm0 for center.
	# But %xmm0 is 0.125. Let's save 0.125 to stack? Or use a different register.
	# Let's use %xmm4 for center.

	# Calculate base address for k
	# base = r8 + rdx
	# k*8 is needed.
	# Let's use %rax as k, and compute offset.

	# This is too many registers. Let's just use a simpler scalar approach.
	# For each k, load 7 doubles, compute, store 1.

	# We'll use memory for intermediate values if needed.
	# Or just careful register usage.

	# Let's use:
	# %xmm0: 0.125
	# %xmm1: center
	# %xmm2: i_plus
	# %xmm3: i_minus
	# %xmm4: j_plus
	# %xmm5: j_minus
	# %xmm6: k_plus  (callee-saved, must save/restore or avoid)
	# %xmm7: k_minus (callee-saved)
	# Let's avoid xmm6/7. Use stack spill for one?
	# Or compute in steps.
	# D_k = k_plus - 2*center + k_minus
	# D_j = j_plus - 2*center + j_minus
	# D_i = i_plus - 2*center + i_minus

	# Load center
	movq	%rax, %r10        # r10 = k
	leaq	(%r8, %rdx, 1), %rsi  # rsi = src row base
	leaq	(%r9, %rdx, 1), %rcx  # rcx = dst row base

	# addr = rsi + r10*8
	# We'll use SIB addressing.

	# Load center
	mulq	$8, %r10          # r10 = k*8
	addq	%rdx, %r10        # r10 = rdx + k*8 (offset from base)

	movsd	(%r8, %r10, 1), %xmm1  # center

	# Load i_plus
	addq	%rbp, %r10        # r10 = offset + plane_stride
	movsd	(%r8, %r10, 1), %xmm2  # i_plus
	subq	%rbp, %r10        # back to k*8+rdx

	# Load i_minus
	subq	%rbp, %r10        # r10 = offset - plane_stride
	movsd	(%r8, %r10, 1), %xmm3  # i_minus
	addq	%rbp, %r10        # back to k*8+rdx

	# Load j_plus
	addq	%rbx, %r10        # r10 = offset + row_stride
	movsd	(%r8, %r10, 1), %xmm4  # j_plus
	subq	%rbx, %r10        # back to k*8+rdx

	# Load j_minus
	subq	%rbx, %r10        # r10 = offset - row_stride
	movsd	(%r8, %r10, 1), %xmm5  # j_minus
	addq	%rbx, %r10        # back to k*8+rdx

	# Load k_plus
	addq	$8, %r10          # r10 = offset + 8
	movsd	(%r8, %r10, 1), %xmm6  # k_plus (callee-saved! Must save/restore)
	# We are using xmm6. We must save it.
	# Let's push it? No, we're in a tight loop.
	# Let's use a different register. Let's use %xmm0? No, that's 0.125.
	# Let's just save/restore xmm6 and xmm7 around the k loop?
	# Or avoid them.
	# Let's use %xmm0 for k_plus and save 0.125 to %xmm1? No, center is in xmm1.
	# This is getting too complex for a quick fix.
	# Let's just use %xmm6 and %xmm7 and save/restore them at the start of the function.
	# Add pushq %xmm6, %xmm7 to prologue.

	# For now, let's assume we can use xmm6/7 and add save/restore.
	# I'll add pushq/popq for xmm6/7 in the final code.

	# Load k_minus
	subq	$16, %r10        # r10 = offset - 8
	movsd	(%r8, %r10, 1), %xmm7  # k_minus
	addq	$16, %r10        # back to offset + 8? No, we added 8 then sub 16 = -8.

	# Compute D_i
	# D_i = i_plus - 2*center + i_minus
	# 2*center
	mulsd	$2.0, %xmm1, %xmm8  # Wait, xmm8 is also callee-saved? No, xmm0-5 are caller, xmm6-15 callee.
	# xmm8 is callee-saved. Let's use %xmm9? Also callee.
	# Let's use %xmm0 (0.125) and %xmm1 (center).
	# We need a temporary. Let's use %xmm8 and save/restore.
	# Or compute 2*center in a way that doesn't need extra reg?
	# i_plus - i_minus - center? No.
	# Let's just use %xmm8 and save/restore.

	# This is too many callee-saved regs.
	# Let's stick to xmm0-5.
	# We have center in xmm1.
	# We need 2*center.
	# Let's compute D_i = i_plus + i_minus - center - center?
	# i_plus + i_minus
	addsd	%xmm2, %xmm3, %xmm2  # xmm2 = i_plus + i_minus
	# subtract 2*center
	# center is in xmm1.
	# xmm2 - center - center
	subsd	%xmm1, %xmm2
	subsd	%xmm1, %xmm2       # xmm2 = D_i

	# Compute D_j
	addsd	%xmm4, %xmm5, %xmm4  # xmm4 = j_plus + j_minus
	subsd	%xmm1, %xmm4
	subsd	%xmm1, %xmm4       # xmm4 = D_j

	# Compute D_k
	# We have k_plus in xmm6, k_minus in xmm7.
	# But we want to avoid them.
	# Let's reload k_plus and k_minus into xmm3 and xmm5? No, they are used.
	# Let's use xmm3 for D_i, xmm5 for D_j.
	# We have D_i in xmm2, D_j in xmm4.
	# We need D_k.
	# Load k_plus into xmm3? No, xmm3 is i_minus (free now? No, we used it).
	# Let's reload k_plus and k_minus into xmm3 and xmm5.
	# But we need D_i and D_j.
	# Let's sum D_i + D_j first.
	addsd	%xmm2, %xmm4, %xmm2  # xmm2 = D_i + D_j

	# Now load k_plus and k_minus.
	# We saved r10 as offset+8? No.
	# Let's just reload.
	# r10 was offset+8 after k_plus load? No, we added 8, then sub 16 for k_minus, then add 16.
	# So r10 is back to offset+8.
	# k_plus is at r10.
	movsd	(%r8, %r10, 1), %xmm3  # k_plus
	# k_minus is at r10-16.
	subq	$16, %r10
	movsd	(%r8, %r10, 1), %xmm5  # k_minus
	addq	$16, %r10

	# D_k = k_plus - 2*center + k_minus
	addsd	%xmm3, %xmm5, %xmm3  # xmm3 = k_plus + k_minus
	subsd	%xmm1, %xmm3
	subsd	%xmm1, %xmm3       # xmm3 = D_k

	# Sum = D_i + D_j + D_k
	addsd	%xmm2, %xmm3, %xmm2  # xmm2 = sum

	# result = center + 0.125 * sum
	# 0.125 is in xmm0.
	mulsd	%xmm0, %xmm2       # xmm2 = 0.125 * sum
	addsd	%xmm1, %xmm2       # xmm2 = center + 0.125 * sum

	# Store result
	# dst_addr = r9 + rdx + k*8
	# We have r10 = offset+8? No, r10 was restored to offset+8.
	# We need offset.
	# Let's recompute offset for store.
	# Or just use the same offset.
	# The offset for center is rdx + k*8.
	# We have r10 = offset+8. So offset = r10-8.
	# Let's just use r10-8.
	subq	$8, %r10
	storesd	%xmm2, (%r9, %r10, 1)
	addq	$8, %r10

	# Next k
	addq	$1, %rax
	cmpq	%r11, %rax
	jl	.Lscalar_k_loop

	# j loop: increment j, check bound
	addq	$1, %rax           # WRONG: rax is k. We need a j counter.
	# We lost the j counter. Let's use %r10 for j.
	# But r10 is used for offsets.
	# This is a mess. Let's restart with a cleaner register allocation.

.Ldone:
	addq	$16, %rsp
	popq	%rbx
	popq	%rbp
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	vzeroupper
	ret

	.size heat3d, .-heat3d
