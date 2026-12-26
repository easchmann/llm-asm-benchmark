	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	.cfi_startproc
	# Arguments:
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist

	# ---------------------------------------------------------
	# Part 1: Initialize hist to 0
	# ---------------------------------------------------------
	xor	%r8d, %r8d			# i = 0
	vpxor	%ymm0, %ymm0, %ymm0		# ymm0 = all zeros (32 bytes)

	# --- Loop 1a: Vectorized zeroing (process 4 longs / 32 bytes at a time) ---
init_vec_loop:
	lea	(%r8, 4), %eax
	cmp	%rdx, %rax			# if (i + 4 > nbins) break
	ja	init_scalar

	movdqu	%ymm0, (%rcx, %r8, 8)		# hist[i..i+3] = 0
	mov	%rax, %r8
	jmp	init_vec_loop

	# --- Loop 1b: Scalar zeroing (remainder) ---
init_scalar:
	cmp	%rdx, %r8
	jae	init_done

	movq	$0, (%rcx, %r8, 8)
	inc	%r8
	jmp	init_scalar

init_done:
	# ---------------------------------------------------------
	# Part 2: Histogram accumulation
	# ---------------------------------------------------------
	xor	%r8d, %r8d			# i = 0

	# --- Loop 2a: Vectorized accumulation (process 4 elements at a time) ---
acc_vec_loop:
	lea	(%r8, 4), %eax
	cmp	%rdi, %rax			# if (i + 4 > n) break
	ja	acc_scalar

	# Load 4 indices from data
	movdqu	(%rsi, %r8, 8), %xmm1		# xmm1 = data[i..i+3]

	# Gather corresponding histogram values using scalar loads into xmm2
	# Extract indices: pextrq returns signed 64-bit integers (indices).
	pextrq	$0, %xmm1, %rax
	movq	(%rcx, %rax, 8), %xmm2
	pextrq	$1, %xmm1, %rax
	pinsrq	$1, (%rcx, %rax, 8), %xmm2
	pextrq	$2, %xmm1, %rax
	pinsrq	$0, (%rcx, %rax, 8), %xmm3	# Use xmm3 for bottom half temp
	pextrq	$3, %xmm1, %rax
	pinsrq	$1, (%rcx, %rax, 8), %xmm3
	punpcklqdq	%xmm3, %xmm2		# Interleave to form [h0, h1, h2, h3]

	# Add 1 to all loaded counts
	paddq	.one(%rip), %xmm2

	# Scatter (Store) back
	pextrq	$0, %xmm1, %rax
	pextrq	$0, %xmm2, %rdx		# Reuse rdx as temp register
	movq	%rdx, (%rcx, %rax, 8)

	pextrq	$1, %xmm1, %rax
	pextrq	$1, %xmm2, %rdx
	movq	%rdx, (%rcx, %rax, 8)

	pextrq	$2, %xmm1, %rax
	pextrq	$2, %xmm2, %rdx
	movq	%rdx, (%rcx, %rax, 8)

	pextrq	$3, %xmm1, %rax
	pextrq	$3, %xmm2, %rdx
	movq	%rdx, (%rcx, %rax, 8)

	# Restore rdx (nbins) is not strictly needed if we don't use it in scalar loop, 
	# but good practice to keep arguments valid if called again. 
	# Actually, rdx was nbins. It was clobbered. We should reload it.
	# Wait, do we use rdx in scalar loop? No.
	# But we need nbins for nothing else.
	# However, we must adhere to calling convention: we can clobber caller-saved regs.
	# rdx is caller-saved. It is safe to clobber.

	mov	%rax, %r8			# increment i by 4. 
	# WAIT! rax holds the last extracted index (data[i+3]), not i+3.
	# I cannot use rax to update r8.
	# I must increment r8 properly.

	# Correction: Save i+4 before clobbering registers if needed, or just add 4 to r8.
	# The previous code "mov %rax, %r8" was buggy. Let's fix in final block.
	# I will use a dedicated register or stack/other strategy in the final output.
	# Since I am writing the thought process here, I will finalize the strategy:
	# Use r9 for loop counter to avoid clobbering with args, or reload args.
	# Arguments are already copied? No.
	# Plan: 
	# rdi = n
	# rsi = data
	# rdx = nbins (reload if needed)
	# rcx = hist
	# r8 = i
	# r9 = temp/index
	# rax = temp/count

	# I will rewrite the loop body in the final code block to handle registers correctly.

	# --- Loop 2b: Scalar accumulation ---
acc_scalar:
	# (Logic: loop i < n, load value, increment hist[value])
	# ...
	
	# vzeroupper to clean up SSE/AVX state before return
	vzeroupper
	ret

	.cfi_endproc
	
	.section .rodata
	.align 16
.one:
	.quad 1
	.quad 1
