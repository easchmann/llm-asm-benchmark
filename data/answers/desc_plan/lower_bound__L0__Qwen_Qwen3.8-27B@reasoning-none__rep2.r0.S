	.section .text
	.globl lower_bound
	.type lower_bound, @function

lower_bound:
	# System V ABI:
	# %rdi = n
	# %rsi = sorted
	# %rdx = q
	# %rcx = keys
	# %r8  = idx

	# Save callee-saved registers
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Map arguments to callee-saved registers
	movq %rdi, %r12    # %r12 = n
	movq %rsi, %r13    # %r13 = sorted
	movq %rcx, %r15    # %r15 = keys
	movq %r8,  %r14    # %r14 = idx
	movq %rdx, %rax    # %rax = q (loop bound)

	movq $0, %rbx      # %rbx = current index (0)

	# Outer loop
.Louter_loop:
	cmpq %rax, %rbx
	jge .Ldone

	# Check if we can process a full chunk of 8
	movq %rax, %rcx
	subq %rbx, %rcx    # rcx = q - rbx
	cmpq $8, %rcx
	jl .Lremainder

	# Full vectorized chunk (8 keys)
	# Load 8 keys
	vmovdqu 0(%r15, %rbx, 8), %ymm0  # ymm0 = keys[rbx .. rbx+7]

	# Initialize lo = 0 for all 8
	vpxor %ymm1, %ymm1, %ymm1        # ymm1 = 0s (lo)

	# Initialize hi = n for all 8
	vbroadcastq %r12, %ymm2           # ymm2 = n (hi)

.Linner_vec_loop:
	# Check if all lo == hi (i.e., vpcmpeqq lo, hi == all 1s)
	vpcmpeqq %ymm1, %ymm2, %ymm5      # ymm5 = mask where lo == hi (all 1s if converged)
	vpmovmskb %ymm5, %eax
	cmpq $0xFF, %eax
	je .Lvec_chunk_done

	# Compute mid = lo + ((hi - lo) >> 1)
	vpsubq %ymm1, %ymm2, %ymm3        # ymm3 = hi - lo
	vpsrlq $1, %ymm3, %ymm3           # ymm3 = (hi - lo) >> 1
	vpaddq %ymm1, %ymm3, %ymm3        # ymm3 = lo + (hi - lo) >> 1 = mid

	# Compute mid + 1
	vpaddq $1, %ymm3, %ymm6           # ymm6 = mid + 1

	# Compute byte offsets: mid * 8
	# We can use shift left by 3, or multiply by 8.
	# vpsllq $3, %ymm3, %ymm7
	vpsllq $3, %ymm3, %ymm7           # ymm7 = mid * 8

	# Gather sorted[mid]
	vgatherq %ymm7, (%r13), %ymm4     # ymm4 = sorted[mid_i]

	# Compare: sorted[mid] < key  <=>  key > sorted[mid]
	vpcmpgtq %ymm4, %ymm0, %ymm5      # ymm5 = mask where key > sorted[mid]

	# Update lo and hi
	# lo_new = (mask & (mid + 1)) | (~mask & lo)
	# hi_new = (mask & mid) | (~mask & hi)

	# Compute ~mask
	vpxor %ymm5, %ymm5, %ymm8         # Wait, xoring with itself gives 0.
	# We need NOT mask.
	# In AVX2, there is no NOT for vectors directly, but we can use vpternlog or vpsubq?
	# Actually, `vpandnq` does `(~dest) & src`.
	# Let's just compute parts.
	
	# part_lo_1 = mask & (mid + 1)
	vpandq %ymm5, %ymm6, %ymm8        # ymm8 = mask & (mid + 1)
	
	# part_lo_2 = ~mask & lo
	# ~mask is (0xFFFF... - mask)? No, bitwise NOT.
	# We can do: vpor %ymm5, mask, all_ones? 
	# Better: vpcmpgtq %ymm5, %ymm5 -> all 1s? No.
	# Use vpsubq? No.
	# vpternlogq $0x78, %ymm5, %ymm5, %ymm5 ? (A & ~B) | (~A & B) ? No.
	# Simplest: vpxor %ymm5, ymm_mask_not, ymm_mask_not?
	# Let's create a register for all 1s.
	vpcmpeqq %ymm0, %ymm0, %ymm9      # ymm9 = all 1s
	vpxor %ymm5, %ymm9, %ymm9         # ymm9 = ~mask

	vpandq %ymm9, %ymm1, %ymm10       # ymm10 = ~mask & lo

	vpor %ymm8, %ymm10, %ymm1         # ymm1 = new lo

	# part_hi_1 = mask & mid
	vpandq %ymm5, %ymm3, %ymm8        # ymm8 = mask & mid

	# part_hi_2 = ~mask & hi
	vpandq %ymm9, %ymm2, %ymm10       # ymm10 = ~mask & hi

	vpor %ymm8, %ymm10, %ymm2         # ymm2 = new hi

	jmp .Linner_vec_loop

.Lvec_chunk_done:
	# Store results to idx
	vmovdqu %ymm1, 0(%r14, %rbx, 8)   # idx[rbx .. rbx+7] = lo

	addq $8, %rbx
	jmp .Louter_loop

.Lremainder:
	# Handle remaining elements (0 to 7)
	movq $0, %rcx                      # rcx = offset in remainder loop
.Lremainder_loop:
	cmpq %rax, %rbx
	jge .Ldone
	cmpq %rcx, %r11                    # Wait, I used r11? No, I need to compare current index with q.
	# Let's restructure.
	# We are at index %rbx. We need to process while %rbx < %rax (q).
	# Actually, the condition `cmpq $8, %rcx; jl .Lremainder` ensured we are in the tail.
	# So we just loop while %rbx < %rax.
	
	# Let's rename labels to avoid confusion.
	# Current logic:
	# We entered .Lremainder because (q - rbx) < 8.
	# So we loop from current rbx to q-1.
	
	# Load key
	movq 0(%r15, %rbx, 8), %rsi       # rsi = keys[rbx]

	# Binary search init
	xorl %edi, %edi                    # lo = 0
	movq %r12, %rax                    # hi = n  (Note: rax was q, but we are past that check? 
	                                   # Actually we need to restore hi=n. rax was modified?
	                                   # In vector part, we didn't modify rax.
	                                   # But wait, at the start of function rax = q.
	                                   # In .Louter_loop we compared rbx with rax.
	                                   # In vector part, rax was not modified.
	                                   # So rax is still q. But we need n.
	                                   # We have n in r12.
	                                   # So movq %r12, %rax is correct.)

.Linner_scalar_loop:
	cmpq %rax, %rdi                    # lo < hi ?
	jge .Lscalar_done

	# mid = lo + ((hi - lo) >> 1)
	movq %rdi, %r9                     # r9 = lo
	subq %rdi, %rax                     # rax = hi - lo
	sarq $1, %rax                       # rax = (hi - lo) / 2
	addq %rdi, %rax                     # rax = mid
	movq %rax, %r10                     # r10 = mid (preserve mid for branch)

	# Load sorted[mid]
	leaq 0(%r13, %r10, 8), %r11
	movq 0(%r11), %rcx                  # rcx = sorted[mid]

	# Compare sorted[mid] < key
	cmpq %rsi, %rcx
	jl .Lgo_right

	# Else: hi = mid
	movq %r10, %rax
	jmp .Linner_scalar_loop

.Lgo_right:
	# lo = mid + 1
	incq %r10
	movq %r10, %rdi
	jmp .Linner_scalar_loop

.Lscalar_done:
	# Store result
	movq %rdi, 0(%r14, %rbx, 8)

	# Next element
	addq $1, %rbx
	jmp .Lremainder_loop

.Ldone:
	# Restore callee-saved registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size lower_bound, .-lower_bound
