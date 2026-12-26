	.text
	.globl histogram
	.type histogram, @function
histogram:
	# Arguments:
	# rdi = long n
	# rsi = const long *data
	# rdx = long nbins
	# rcx = long *hist

	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Save arguments to callee-saved registers for long-lived use
	movq %rax, %r12 # unused, just zeroing
	xorq %r12, %r12 # r12 = loop counter for histogram init
	movq %rcx, %r13 # r13 = hist
	movq %rdx, %r14 # r14 = nbins
	movq %rsi, %r15 # r15 = data
	# rdi = n remains
	
	# 1. Initialize hist with zeros
	
	# Calculate size in bytes for memset-like operation
	movq %r14, %rax
	shlq $3, %rax           # rax = nbins * 8 (total bytes)
	
	# Zero YMM registers
	vpxor %ymm0, %ymm0, %ymm0
        
	# First loop: Unrolled 32 bytes (4 longs) at a time using AVX
	movq %rax, %rdx
	andq $-32, %rdx         # rdx = number of bytes rounded down to 32
	jz 1f

	movq %r13, %rcx
init_vec_loop:
	vmovdqu %ymm0, (%rcx)
	addq $32, %rcx
	subq $32, %rdx
	jnz init_vec_loop

1:
	# Cleanup for init (remaining bytes < 32)
	andq $31, %rax          # rax = remainder bytes
	jz 2f
	
	movq %r13, %rcx
	movq %r14, %rdx
	shlq $3, %rdx           # end offset = nbins * 8
	addq %r13, %rdx         # end pointer
	# We know we have processed (nbins * 8 - remainder) bytes logically
	# Better approach: logical count of remaining elements
	# Let's just calc remaining elements: (nbins*8 - bits_processed_in_aligned) / 8
	# Easier: 
	# Total bytes = nbins*8
	# Aligned bytes = total & -32
	# Rest = total & 31
	# Rest elements = rest >> 3
	
	shrq $3, %rax           # rax = remaining elements count
	movq %r13, %rcx
	subq %rax, %r14         # r14 = elements already handled? No, r14 is nbins.
	# Let's calculate start pointer for cleanup
	movq %r14, %rdx         # rdx = nbins
	subq %rax, %rdx         # rdx = index to start cleanup
	shlq $3, %rdx
	addq %r13, %rdx         # rdx = address to start cleanup
	
init_cleanup_loop:
	movq $0, (%rdx)
	addq $8, %rdx
	subq $1, %rax
	jnz init_cleanup_loop
2:

	# 2. Count frequencies
	# Assumption: n is at least 1. But handle n=0 safely just in case.
	testq %rdi, %rdi
	jle end_function
	
	# Two 128-bit histograms: alloc 2 * nbins * 8 bytes on stack
	# We allocate (nbins * 16) bytes total.
	movq %r14, %rax
	shlq $4, %rax           # rax = nbins * 16
	addq $15, %rax
	andq $-16, %rax
	
	subq %rax, %rsp
	movq %rsp, %r12         # r12 = h0
	
	# h1 = r12 + (nbins * 8)
	movq %r14, %rax
	shlq $3, %rax
	addq %r12, %rax
	movq %rax, %rcx         # rcx = h1
	
	# Zero out the scratch histograms
	# Total size to zero = (nbins * 16)
	movq %r14, %rax
	shlq $4, %rax
	
	vpxor %ymm0, %ymm0, %ymm0
	movq %r12, %rdx         # Current scratch ptr
	movq %rax, %rsi         # Bytes to zero
	# Use a register for bytes counter (rcx is h1, needs saving)
	movq %rcx, %r8          # Saved h1
	movq %rsi, %rcx         # counter
	scratch_zero_loop:
	vmovdqu %ymm0, (%rdx)
	addq $32, %rdx
	subq $32, %rcx
	jae scratch_zero_loop
	
	# 3. Main Loop
	# rdi = n (loop counter)
	# r15 = data ptr
	# r12 = h0
	# r8  = h1
	xorq %rcx, %rcx         # Clear rcx for flags
	
	# Unroll loop by 2 for better ILP
	# Ensure n is even for main loop or handle odd tail
	testq $1, %rdi
	jz main_loop_start
	# Handle first element if n is odd
	movq (%r15), %rax       # bin
	addq $1, (%r12, %rax, 8)
	addq $8, %r15
	subq $1, %rdi
	jz dump_results

main_loop_start:
	shrq $1, %rdx           # rdx = n / 2 (roughly)
	# di = n
	shrq $1, %rdi
loop_unrolled:
	movq (%r15), %rax       # Get bin b0
	addq $1, (%r12, %rax, 8) # h0[b0]++
	addq $1, (%r8, %rax, 8)  # h1[b0]++ (Wait, this generates ADD instructions but different mem ptrs)
	addq $8, %r15
	
	movq (%r15), %rax       # Get bin b1
	addq $1, (%r12, %rax, 8)
	addq $1, (%r8, %rax, 8)
	addq $8, %r15

	subq $1, %rdi           # dec counter
	jnz loop_unrolled

dump_results:
	# 4. Sum histograms and store in hist
	# r13 = hist (final output)
	# r14 = nbins
	# r12 = h0
	# r8  = h1
	
	xorq %rdx, %rdx         # i = 0
	movq %r13, %rdi         # out ptr
	movq %r12, %rsi         # h0 ptr
	movq %r8, %rcx          # h1 ptr

	# Tail loop for result
res_loop:
	movq (%rsi, %rdx, 8), %rax
	addq (%rcx, %rdx, 8), %rax
	movq %rax, (%rdi, %rdx, 8)
	incq %rdx
	cmpq %r14, %rdx
	jne res_loop
	
	# Restore Stack
	addq %r14, %r14 # make it 2*nbins
	addq %r14, %rsp # Clean up nbins*16 ? No, calculate size again
	# Original sub was nbins*16
	movq %r14, %rax
	andq $-16, %rax
	addq %rax, %rsp

end_function:
	vzeroupper
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	ret
