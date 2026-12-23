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

	# Precompute vector of 1s for adding 1 to mid
	vpcmpeqq %xmm1, %xmm1, %xmm9   # xmm9 = all 1s
	vpsrlq $63, %xmm9, %xmm9       # xmm9 = 1
	vbroadcastq %xmm9, %ymm9       # ymm9 = 1 (all 8 lanes)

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
	cmpl $0xFF, %eax                  # Compare as 32-bit int
	je .Lvec_chunk_done

	# Compute mid = lo + ((hi - lo) >> 1)
	vpsubq %ymm1, %ymm2, %ymm3        # ymm3 = hi - lo
	vpsrlq $1, %ymm3, %ymm3           # ymm3 = (hi - lo) >> 1
	vpaddq %ymm1, %ymm3, %ymm3        # ymm3 = lo + (hi - lo) >> 1 = mid

	# Compute mid + 1
	vpaddq %ymm3, %ymm9, %ymm6        # ymm6 = mid + 1

	# Compute byte offsets: mid * 8
	vpsllq $3, %ymm3, %ymm7           # ymm7 = mid * 8

	# Gather sorted[mid]
	# Syntax: vpgatherqq %ymm_dst, (base), %ymm_index
	# But wait, the index register must be the VSIB index.
	# The memory operand is (base).
	# The index is %ymm7.
	# However, the base is %r13.
	# So: vpgatherqq %ymm4, (%r13), %ymm7
	# Let's verify GAS syntax for VSIB.
	# vpgatherqq %ymm4, (%r13), %ymm7
	vpgatherqq %ymm4, (%r13), %ymm7   # ymm4 = sorted[mid_i]

	# Compare: sorted[mid] < key  <=>  key > sorted[mid]
	vpcmpgtq %ymm4, %ymm0, %ymm5      # ymm5 = mask where key > sorted[mid]

	# Update lo and hi
	# lo_new = (mask & (mid + 1)) | (~mask & lo)
	# hi_new = (mask & mid) | (~mask & hi)

	# Compute ~mask
	vpxor %ymm5, %ymm5, %ymm11        # We need a ~mask. Let's use another reg or clobber.
	# We have ymm9 = 1s. That's not all 1s for AND NOT.
	# Let's make a all_ones register.
	# Or use vpandnq which takes ~src & dst.
	# We want ~mask. 
	# Let's create all_ones in ymm11? 
	# vpcmpeqq %ymm1, %ymm1, %ymm11  # all 1s
	# vpxor %ymm5, %ymm11, %ymm11    # ~mask
	
	vpcmpeqq %ymm1, %ymm1, %ymm11    # ymm11 = all 1s
	vpxor %ymm5, %ymm11, %ymm11      # ymm11 = ~mask

	# part_lo_1 = mask & (mid + 1)
	vpandq %ymm5, %ymm6, %ymm8        # ymm8 = mask & (mid + 1)

	# part_lo_2 = ~mask & lo
	vpandq %ymm11, %ymm1, %ymm10      # ymm10 = ~mask & lo

	vpor %ymm8, %ymm10, %ymm1         # ymm1 = new lo

	# part_hi_1 = mask & mid
	vpandq %ymm5, %ymm3, %ymm8        # ymm8 = mask & mid

	# part_hi_2 = ~mask & hi
	vpandq %ymm11, %ymm2, %ymm10      # ymm10 = ~mask & hi

	vpor %ymm8, %ymm10, %ymm2         # ymm2 = new hi

	jmp .Linner_vec_loop

.Lvec_chunk_done:
	# Store results to idx
	vmovdqu %ymm1, 0(%r14, %rbx, 8)   # idx[rbx .. rbx+7] = lo

	addq $8, %rbx
	jmp .Louter_loop

.Lremainder:
	# Handle remaining elements (0 to 7)
	# We are at index %rbx. We need to process while %rbx < %rax (q).

.Lremainder_loop:
	cmpq %rax, %rbx
	jge .Ldone

	# Load key
	movq 0(%r15, %rbx, 8), %rsi       # rsi = keys[rbx]

	# Binary search init
	xorl %edi, %edi                    # lo = 0
	movq %r12, %rax                    # hi = n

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
