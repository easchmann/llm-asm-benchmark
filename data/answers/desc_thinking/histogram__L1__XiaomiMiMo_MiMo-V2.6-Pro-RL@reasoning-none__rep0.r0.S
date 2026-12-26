	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	# Arguments (System V AMD64 ABI):
	# rdi: n (number of elements in data)
	# rsi: data (pointer to input array)
	# rdx: nbins (number of bins in hist)
	# rcx: hist (pointer to output array)

	# ---------------------------------------------------------
	# Part 1: Initialize hist array to 0
	# ---------------------------------------------------------
    
	# Save pointer to hist in r8 for later use in the accumulation loop
	mov	%rcx, %r8
	
	# Since n, nbins >= 1, the arrays are non-empty. We can use a do-while style loop.
	
	xor	%eax, %eax			# Prepare 0 for vectorization
	
	# Check if we can use AVX (256-bit, 4 elements)
	# We need to ensure rcx is 32-byte aligned? Not strictly required for vmovdqu,
	# but usually faster. We just use unaligned moves to keep code simple and robust.
	# Check vectorizability: rdx (nbins) >= 4?
	cmp	$4, %rdx
	jge	.init_avx
	
	# Check if we can use SSE2 (128-bit, 2 elements). rdx >= 2?
	cmp	$2, %rdx
	jge	.init_sse
	
	# Scalar fallback for rdx == 1
	movq	$0, (%rcx)
	jmp	.init_done

.init_avx:
	mov	%rdx, %r9			# r9 will hold remaining count
	nop					# Alignment padding

.init_avx_loop:
	vmovdqa	%ymm0, %ymm0			# vzeroupper equivalent without dependency
	# Actually, to zero quickly:
	vpxor	%xmm0, %xmm0, %xmm0		# Zero ymm0
	vmovdqu	%ymm0, (%rcx)			# Store 32 bytes (4 longs)
	add	$32, %rcx
	sub	$4, %r9
	cmp	$4, %r9
	jge	.init_avx_loop
	
	vzeroupper
	
	# Handle remainder (1 to 3 elements)
	test	%r9, %r9
	jz	.init_done
.init_scalar_rem_avx:
	movq	$0, (%rcx)
	add	$8, %rcx
	dec	%r9
	jnz	.init_scalar_rem_avx
	jmp	.init_done

.init_sse:
	mov	%rdx, %r9
	pxor	%xmm0, %xmm0			# Zero xmm0 (16 bytes)

.init_sse_loop:
	movdqu	%xmm0, (%rcx)			# Store 16 bytes (2 longs)
	add	$16, %rcx
	sub	$2, %r9
	cmp	$2, %r9
	jge	.init_sse_loop
	
	# Handle remainder (1 element)
	test	%r9, %r9
	jz	.init_done
	movq	$0, (%rcx)

.init_done:
	# hist (r8) is zeroed. Mentally: n (rdi), data (rsi).

	# ---------------------------------------------------------
	# Part 2: Accumulate Data
	# ---------------------------------------------------------
	
	# Loop over n elements
	xor	%eax, %eax			# i = 0

.loop_main:
	mov	(%rsi, %rax, 8), %rcx		# val = data[i] (Bin Index)
	
	incl	(%r8, %rcx, 8)			# hist[val] += 1
	
	inc	%rax
	cmp	%rdi, %rax
	jne	.loop_main

	ret
	
	.size	histogram, .-histogram
