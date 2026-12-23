	.text
	.globl histogram
	.type histogram, @function

histogram:
	# void histogram(long n, const long *data, long nbins, long *hist)
	# %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist

	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %r12

	# Save hist base in %r12 (callee-saved)
	movq    %rcx, %r12

	# --- Zero out hist[0..nbins-1] ---
	# %rcx = current write pointer (starts at hist)
	# %rdx = remaining count (starts at nbins)

	# Loop: process 4 longs (32 bytes) at a time with 256-bit stores
.zero_loop:
	cmpq    $4, %rdx
	jl      .zero_tail
	vpxor   %ymm0, %ymm0, %ymm0
	vmovdqu %ymm0, (%rcx)
	addq    $32, %rcx
	subq    $4, %rdx
	jmp     .zero_loop

.zero_tail:
	# Handle remainder: 3, 2, or 1 (0 means nothing to do)
	cmpq    $3, %rdx
	jl      .zero_two_or_one
	# rem == 3: store 2 (128-bit) + 1 (scalar)
	vpxor   %xmm0, %xmm0, %xmm0
	vmovdqu %xmm0, (%rcx)
	addq    $16, %rcx
	movq    $0, (%rcx)
	jmp     .zero_done

.zero_two_or_one:
	cmpq    $2, %rdx
	jl      .zero_one_or_zero
	# rem == 2: store 2 (128-bit)
	vpxor   %xmm0, %xmm0, %xmm0
	vmovdqu %xmm0, (%rcx)
	jmp     .zero_done

.zero_one_or_zero:
	cmpq    $1, %rdx
	jl      .zero_done
	# rem == 1: store 1 (scalar)
	movq    $0, (%rcx)

.zero_done:
	vzeroupper

	# --- Counting loop ---
	# %r12 = hist base
	# %rsi = data base
	# %rdi = n

	movq    %rdi, %r8          # %r8 = remaining element count

.count_loop:
	testq   %r8, %r8
	jz      .count_done
	movq    (%rsi), %r10        # %r10 = data[i] (bin index)
	addq    $8, %rsi
	movq    (%r12, %r10, 8), %rax   # load hist[bin]
	addq    $1, %rax
	movq    %rax, (%r12, %r10, 8)   # store hist[bin]
	decq    %r8
	jmp     .count_loop

.count_done:
	popq    %r12
	leave
	ret

	.size histogram, .-histogram
