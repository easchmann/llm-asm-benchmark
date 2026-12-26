	.text
	.globl histogram
	.type histogram, @function
histogram:
	# Arguments:
	# %rdi = n
	# %rsi = data
	# %rdx = nbins
	# %rcx = hist

	# --- Zero hist ---
	# We handle histogram zeroing using 256-bit AVX2 vectors if possible.
	# Since we are writing zeros, we do not worry about alignment (nt stores prefer alignment but s/d-stores handle unaligned).
	
	xor %eax, %eax # Zero register for comparison/scratch
	
	# Compute nbins % 4 and nbins / 4
	mov %rdx, %r8
	and $3, %r8			# r8 = nbins % 4
	shr $2, %rdx		# rdx = nbins / 4 (quadword count in terms of ymm)

	# Test if vector loop is needed
	test %rdx, %rdx
	jz .zero_scalar_prep

	vpxor %ymm0, %ymm0, %ymm0 # Reset YMM0

.zero_vec_loop:
	vmovntdq %ymm0, (%rcx)
	add $32, %rcx
	dec %rdx
	jnz .zero_vec_loop

	sfence # Ensure non-temporal writes are visible

.zero_scalar_prep:
	# Check for tail
	test %r8, %r8
	jz .zero_done

.zero_scalar_loop:
	movq $0, (%rcx)
	add $8, %rcx
	dec %r8
	jnz .zero_scalar_loop

.zero_done:

	# --- Increment Histogram ---
	# rdi = n (counter)
	# rsi = data (ptr)
	# rcx = hist (ptr)

	test %rdi, %rdi
	jz .function_done

.histogram_loop:
	# Load data[i] (%rsi)
	movq (%rsi), %rax
	# Increment hist[%rax]
	incq (%rcx, %rax, 8)
	# Advance input and counter
	addq $8, %rsi
	dec %rdi
	jnz .histogram_loop

.function_done:
	vzeroupper
	ret

	.size histogram, .-histogram
