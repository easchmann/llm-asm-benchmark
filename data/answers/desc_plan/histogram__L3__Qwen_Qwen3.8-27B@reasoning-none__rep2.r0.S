	.text
	.globl histogram
	.type histogram, @function

histogram:
	# Arguments (System V x86-64):
	# %rdi: n
	# %rsi: data (const long *)
	# %rdx: nbins
	# %rcx: hist (long *)

	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Save arguments into callee-saved registers
	movq %rdi, %r15      # r15 = n (remaining count)
	movq %rsi, %r12      # r12 = data pointer
	movq %rdx, %r14      # r14 = nbins
	movq %rcx, %r13      # r13 = hist pointer

	# Zero out hist[0..nbins-1]
	# Use AVX to zero 4 longs at a time (32 bytes per ymm store)
	movq %r14, %rax
	shrq $2, %rax        # rax = nbins / 4
	movq %r14, %rcx
	andq $3, %rcx        # rcx = nbins % 4

	# Vector zeroing loop
	testq %rax, %rax
	jz .Lzero_scalar
	pxor %xmm0, %xmm0    # zero out xmm0 (works for ymm too with vpxor, but let's use proper AVX)
	vpxor %ymm0, %ymm0, %ymm0
	# Actually, let's use a proper AVX xor:
	# vpxor %ymm0, %ymm0, %ymm0  -> this zeros ymm0
	movq %r14, %r8       # not needed, we use rax as counter
	movq %r13, %r9       # r9 = current hist pointer for zeroing
.Lzero_vec_loop:
	vmovupd %ymm0, (%r9)
	addq $32, %r9
	decq %rax
	jnz .Lzero_vec_loop

.Lzero_scalar:
	testq %rcx, %rcx
	jz .Ldone_zero
	movq $0, %r8
.Lzero_scalar_loop:
	movq %r8, (%r9)
	addq $8, %r9
	decq %rcx
	jnz .Lzero_scalar_loop

.Ldone_zero:
	# Now process data array
	# r12 = data pointer
	# r13 = hist base
	# r15 = n (remaining)

	testq %r15, %r15
	jz .Lepilogue

.Ldata_loop:
	movq (%r12), %r8     # r8 = *data
	addq $8, %r12        # data++
	leaq (%r13, %r8, 8), %r9  # r9 = &hist[r8]
	incq (%r9)           # hist[r8]++
	decq %r15
	jnz .Ldata_loop

.Lepilogue:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	ret

	.size histogram, .-histogram
