	.text
	.globl histogram
	.type histogram, @function
histogram:
	# Arguments:
	# %rdi = n
	# %rsi = data
	# %rdx = nbins
	# %rcx = hist

	# Requirement: Save callee-saved register %rbx (which we'll use for hist base)
	push %rbx
	# Preserve %rcx (hist base) in %rbx because the zeroing loop advances %rcx
	mov %rcx, %rbx

	# --- Zero hist ---
	# We use AVX2 vmovntdq to zero the array efficiently.
	
	# Compute nbins % 4 and nbins / 4 (using 256-bit/32-byte stores = 4 qwords)
	mov %rdx, %r8
	and $3, %r8			# r8 = nbins % 4
	shr $2, %rdx		# rdx = nbins / 4 (count of ymm operations)

	test %rdx, %rdx
	jz .zero_scalar_prep

	vpxor %ymm0, %ymm0, %ymm0 # Set YMM0 to all zeros

.zero_vec_loop:
	# vmovntdq does not require 32-byte alignment for AVX
	vmovntdq %ymm0, (%rcx)
	add $32, %rcx
	dec %rdx
	jnz .zero_vec_loop

	sfence # Ensure non-temporal writes are visible before regular stores

.zero_scalar_prep:
	test %r8, %r8
	jz .zero_done

.zero_scalar_loop:
	movq $0, (%rcx)
	add $8, %rcx
	dec %r8
	jnz .zero_scalar_loop

.zero_done:

	# --- Increment Histogram ---
	# %rdi = n (counter)
	# %rsi = data (ptr)
	# %rbx = hist (base ptr)
	
	test %rdi, %rdi
	jz .function_done

.histogram_loop:
	# Load data[i]
	movq (%rsi), %rax
	
	# Ensure valid index (0 <= rax < nbins). 
	# Since guarantees exist (0 <= data[i] <= nbins-1), rax is always 
	# a valid index relative to the base %rbx.
	
	# Increment hist[data[i]]
	incq (%rbx, %rax, 8)
	
	# Advance input pointer and decrement counter
	addq $8, %rsi
	dec %rdi
	jnz .histogram_loop

.function_done:
	# Restore %rbx and clear upper YMM bits if AVX was used
	vzeroupper
	pop %rbx
	ret

	.size histogram, .-histogram
