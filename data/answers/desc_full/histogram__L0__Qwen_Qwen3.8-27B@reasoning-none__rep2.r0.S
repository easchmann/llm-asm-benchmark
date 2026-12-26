	.text
	.globl histogram
	.type histogram, @function

histogram:
	# Arguments (System V AMD64 ABI):
	# %rdi = n
	# %rsi = data
	# %rdx = nbins
	# %rcx = hist

	# Save callee-saved registers we will use
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r8

	# Set up registers
	movq %rdi, %r12       # r12 = n
	movq %rsi, %r13       # r13 = data
	movq %rdx, %r14       # r14 = nbins
	movq %rcx, %r15       # r15 = hist

	# Zero out hist[0..nbins-1]
	# Use a loop with AVX2 to zero 4 longs at a time (32 bytes)
	movq %r14, %rax
	shrq $2, %rax         # rax = nbins / 4 (number of 32-byte chunks)
	jz .Lskip_zero

	movq %rax, %r8        # r8 = counter for zero loop
	movq $0, %rax
.Lzero_loop:
	vmovdqa %ymm0, 0(%r15,%r8,32)
	vmovdqa %ymm0, 32(%r15,%r8,32)
	vmovdqa %ymm0, 64(%r15,%r8,32)
	vmovdqa %ymm0, 96(%r15,%r8,32)
	decq %r8
	jnz .Lzero_loop

.Lskip_zero:
	# Handle remaining elements if nbins not divisible by 4
	movq %r14, %rax
	andq $3, %rax
	jz .Lzero_done
	movq %r14, %rbx
	subq %rbx, %r14       # temp: we need to compute offset
	# Actually let me redo this more carefully
	movq %r14, %rbx       # rbx = nbins
	shrq $2, %rbx         # rbx = nbins >> 2
	shlq $3, %rbx         # rbx = (nbins >> 2) << 3 = nbins - (nbins & 3)
	# Wait, (nbins>>2)<<3 = nbins - (nbins & 3) only if nbins & 3 is handled correctly
	# nbins = q*4 + r, (nbins>>2) = q, q*8 = (q*4)*2 = (nbins - r)*2. That's not right.
	# Let me use a different approach.
	# offset_bytes = (nbins / 4) * 32
	movq %r14, %rbx
	shrq $2, %rbx
	shlq $5, %rbx         # rbx = (nbins/4) * 32
	movq %r15, %rdi
	addq %rbx, %rdi       # rdi = hist + (nbins/4)*32
	# Now zero remaining (nbins % 4) longs
	movq %r14, %rax
	andq $3, %rax
	jz .Lzero_done
	movq $0, %r12
	movq $0, %r13
	movq $0, %r14
	movq $0, %r8
	movq %rax, %rbx       # rbx = remaining count
.Lzero_tail:
	movq $0, (%rdi,%rbx,8)
	subq $8, %rbx
	movq $0, (%rdi,%rbx,8)
	subq $8, %rbx
	movq $0, (%rdi,%rbx,8)
	subq $8, %rbx
	movq $0, (%rdi,%rbx,8)
	subq $8, %rbx
	jnz .Lzero_tail

.Lzero_done:

	# Main loop: for i = 0; i < n; i++: hist[data[i]]++
	# Use vectorized approach
	# Process 4 elements at a time
	movq %r12, %rax       # rax = n
	shrq $2, %rax         # rax = n/4
	jz .Lmain_skip

	movq %rax, %r8        # r8 = vector iteration count
	xorq %rax, %rax       # rax = 0 (offset index)
.Lmain_loop:
	# Load 4 longs from data
	vpmovzxdq %ymm0, 0(%r13,%rax,8)
	# Now ymm0 has 4 64-bit zero-extended values
	# We need to use each as an index into hist
	# Extract each and do the increment
	# Since we can't easily do 4 scatter adds in one instruction efficiently
	# without AVX-512, we'll do it element-wise but keep the vector load

	# Extract element 0
	vpextractq $0, %ymm0, %rax
	movq (%r15,%rax,8), %rcx
	incl %rcx
	movq %rcx, (%r15,%rax,8)

	# Extract element 1
	vpextractq $1, %ymm0, %rax
	movq (%r15,%rax,8), %rcx
	incl %rcx
	movq %rcx, (%r15,%rax,8)

	# Extract element 2
	vpextractq $2, %ymm0, %rax
	movq (%r15,%rax,8), %rcx
	incl %rcx
	movq %rcx, (%r15,%rax,8)

	# Extract element 3
	vpextractq $3, %ymm0, %rax
	movq (%r15,%rax,8), %rcx
	incl %rcx
	movq %rcx, (%r15,%rax,8)

	addq $32, %rax        # advance by 4 * 8 bytes
	decq %r8
	jnz .Lmain_loop

.Lmain_skip:
	# Handle remaining elements
	movq %r12, %rax
	andq $3, %rax
	jz .Ldone

	movq %r12, %rbx
	shrq $2, %rbx
	shlq $3, %rbx         # rbx = (n/4)*8 = offset into data
	addq %rbx, %r13       # r13 = data + (n/4)*8
	movq %rax, %rbx       # rbx = remaining count
.Lmain_tail:
	movq (%r13,%rbx,8), %rax
	movq (%r15,%rax,8), %rcx
	incl %rcx
	movq %rcx, (%r15,%rax,8)
	subq $8, %rbx
	movq (%r13,%rbx,8), %rax
	movq (%r15,%rax,8), %rcx
	incl %rcx
	movq %rcx, (%r15,%rax,8)
	subq $8, %rbx
	movq (%r13,%rbx,8), %rax
	movq (%r15,%rax,8), %rcx
	incl %rcx
	movq %rcx, (%r15,%rax,8)
	subq $8, %rbx
	movq (%r13,%rbx,8), %rax
	movq (%r15,%rax,8), %rcx
	incl %rcx
	movq %rcx, (%r15,%rax,8)
	subq $8, %rbx
	jnz .Lmain_tail

.Ldone:
	# Restore callee-saved registers
	popq %r8
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	ret

	.size histogram, .-histogram
