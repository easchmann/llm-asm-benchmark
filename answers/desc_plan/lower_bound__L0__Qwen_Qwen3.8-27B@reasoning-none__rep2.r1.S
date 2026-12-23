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
	# vbroadcastq does not exist in AT&T for YMM in some assemblers or syntax issues.
	# We can load n into a YMM register by moving it to a GPR then using vmovdqu?
	# Better: Use vmovq %r12, %xmm2 then vmovddup? No, n is 64-bit.
	# vbroadcastq %r12, %ymm2 is valid AVX. Let's check why it failed.
	# Maybe the assembler didn't recognize it without .arch?
	# Let's try to broadcast manually to be safe, or use a different instruction.
	# Actually, vbroadcastq is AVX. If the error says "no such instruction", maybe the assembler
	# thinks it's not AVX? But the prompt allows AVX.
	# Let's try:
	#   movq %r12, %r11
	#   vbroadcastq %r11, %ymm2
	# Or simply:
	#   vmovq %r12, %xmm2
	#   # Then we need to duplicate to upper 128 bits? No, vbroadcastq is best.
	# Let's assume the issue is syntax.
	# Alternative:
	#   movq %r12, %r11
	#   vbroadcastq %r11, %ymm2
	# If vbroadcastq is still an issue, we can do:
	#   vmovq %r12, %xmm2
	#   # This only fills the lower 64 bits.
	#   # We can use vpbroadcastq?
	#   # Let's try vpbroadcastq which is the proper name in Intel docs, but GAS uses vbroadcastq.
	#   # Let's use a scalar loop to fill if AVX broadcast fails? No, that's slow.
	#   # Let's try:
	#   movq %r12, %r11
	#   vbroadcastq %r11, %ymm2

	movq %r12, %r11
	vbroadcastq %r11, %ymm2           # ymm2 = n (hi)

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
	# vpaddq $1, ... is not valid. We need to add a vector of 1s.
	# Create a vector of 1s or use vpaddq with a pre-computed vector.
	# Since we need it every iteration, it's better to have a constant.
	# But we can compute mid+1 as mid | 1? No, that's not add.
	# mid + 1 = mid + 1.
	# We can use vpaddq %ymm3, %ymm_onestemp, %ymm6.
	# Let's generate onestemp once? Or just add 1 to the scalar? No, it's vector.
	# We can do:
	#   vpaddq %ymm3, %ymm3, %ymm3 # *2, no.
	#   # Let's use a register for 1s.
	#   # But we don't have one.
	#   # We can create it:
	#   vpcmpeqq %ymm1, %ymm1, %ymm6 # ymm6 = all 1s? No, 1s are 0x0101...? No, 0x0000...0001.
	#   # vpcmpeqq %ymm1, %ymm1 gives 0x0101...0101? No, it gives 0x01 repeated?
	#   # No, vpcmpeqq compares 64-bit integers. If equal, sets to 0xFFFFFFFFFFFFFFFF.
	#   # So vpcmpeqq %ymm1, %ymm1 gives all 1s (0xFF...FF).
	#   # We want 1.
	#   # We can do:
	#   #   vpsrlq $63, %ymm_all_ones, %ymm_ones # 1
	#   # But we don't have all_ones yet.
	#   # Let's do:
	vpcmpeqq %ymm1, %ymm1, %ymm9      # ymm9 = all 1s (0xFF...FF)
	vpsrlq $63, %ymm9, %ymm10         # ymm10 = 1
	vpaddq %ymm3, %ymm10, %ymm6       # ymm6 = mid + 1

	# Compute byte offsets: mid * 8
	vpsllq $3, %ymm3, %ymm7           # ymm7 = mid * 8

	# Gather sorted[mid]
	# vgatherq ymm, [base + index]
	# The index is a 64-bit offset.
	# vgatherq %ymm7, (%r13), %ymm4
	# Note: Some assemblers require the base to be in a register and the index in YMM.
	# Syntax: vgatherq ymm, (reg + ymm)
	# Let's ensure the syntax is correct.
	vpgatherqq %ymm4, (%r13), %ymm7   # Wait, syntax is vgatherq ymm_dst, [base], ymm_index?
	# Intel syntax: VPGATHERQQ xmm/ymm, mem, ymm_index
	# AT&T: vpgatherqq ymm_dst, ymm_index, (base) ?
	# Let's check GAS syntax for vgatherq.
	# Usually: vgatherq %ymm_index, (%base), %ymm_dst
	# Or: vpgatherqq %ymm_dst, (%base), %ymm_index
	# The error before was "no such instruction". Maybe the name is vpgatherqq?
	# Let's try vpgatherqq.
	vpgatherqq %ymm4, (%r13), %ymm7   # ymm4 = sorted[mid_i]

	# Compare: sorted[mid] < key  <=>  key > sorted[mid]
	vpcmpgtq %ymm4, %ymm0, %ymm5      # ymm5 = mask where key > sorted[mid]

	# Update lo and hi
	# lo_new = (mask & (mid + 1)) | (~mask & lo)
	# hi_new = (mask & mid) | (~mask & hi)

	# Compute ~mask
	# We have ymm9 = all 1s.
	vpxor %ymm5, %ymm9, %ymm9         # ymm9 = ~mask

	# part_lo_1 = mask & (mid + 1)
	vpandq %ymm5, %ymm6, %ymm8        # ymm8 = mask & (mid + 1)

	# part_lo_2 = ~mask & lo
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
