	.text
	.globl axpy
	.type axpy, @function

axpy:
	# System V AMD64 ABI:
	# %rdi = n (long)
	# %xmm1 = a (double)
	# %rsi = x (const double *)
	# %rdx = y (double *)

	# Save callee-saved registers if needed
	# We'll use %rax, %rcx, %rdi, %rsi, %rdx
	# But we need to preserve some. Let's see.

	# We need to compute y[i] += a * x[i] for i = 0 to n-1

	# n is at least 1

	# Let's use a loop. We can process multiple elements at a time using SIMD.
	# Let's process 4 doubles at a time (32 bytes) using AVX, or 2 doubles at a time (16 bytes) using SSE.

	# Let's use AVX to process 4 doubles at a time for better performance.

	# But we need to be careful: n might not be a multiple of 4.

	# Strategy:
	# 1. Process the bulk in chunks of 4 (or more) using SIMD
	# 2. Handle the remainder with scalar operations

	# Let's use AVX2/AVX to load 4 doubles at a time.

	# Save %rbp? Actually, we don't need to push/pop %rbp if we don't use the stack frame.
	# But we need to save callee-saved registers: %rbx, %rsp, %r12, %r13, %r14, %r15, %r14
	# We'll use %rax, %rcx, %rdi, %rsi, %rdx as temporaries.
	# We need to save %rbx if we use it. Let's not use %rbx to avoid saving it.
	# Actually, let's just use a simple approach.

	# Move a into a YMM register
	vmovsd (%rsp, 8+0*8), %xmm0  # Wait, in System V, the second argument (a) is in %xmm1
	# Actually, in the System V ABI for C:
	# - First 6 integer arguments: %rdi, %rsi, %rdx, %rcx, %r8, %r9
	# - First 8 floating point arguments: %xmm0-%xmm7

	# For axpy(long n, double a, const double *x, double *y):
	# n -> %rdi
	# a -> %xmm0 (first double argument)
	# x -> %rsi (second integer argument)
	# y -> %rdx (third integer argument)

	# Wait, let me double-check. The function signature is:
	# void axpy(long n, double a, const double *x, double *y)
	# 
	# Integer arguments in order: n, x, y
	# Floating point arguments in order: a
	#
	# So:
	# n -> %rdi
	# x -> %rsi
	# y -> %rdx
	# a -> %xmm0

	# Let's proceed.

	# Broadcast a into a YMM register
	vbroadcastsd %xmm0, %ymm0  # ymm0 = a (broadcast to 4 lanes)

	# We'll use a loop that processes 4 doubles at a time.
	# Count of 4-double chunks
	mov %rdi, %rax          # %rax = n
	shr $2, %rax            # %rax = n / 4 (number of 4-element chunks)
	
	# If n is not a multiple of 4, we'll handle the remainder later.
	
	# Let's set up pointers
	mov %rsi, %rcx          # %rcx = x pointer
	mov %rdx, %r8           # %r8 = y pointer
	
	# Loop through 4-element chunks
	cmp $0, %rax
	jle .Laxpy_done_bulk

.Laxpy_bulk_loop:
	# Load 4 doubles from x (32 bytes)
	vmovupd (%rcx), %ymm1
	# Load 4 doubles from y (32 bytes)
	vmovupd (%r8), %ymm2
	# ymm2 += ymm0 * ymm1
	vmulpd %ymm0, %ymm1, %ymm3
	vaddpd %ymm3, %ymm2, %ymm2
	# Store back to y
	vmovupd %ymm2, (%r8)
	
	# Advance pointers
	add $32, %rcx
	add $32, %r8
	dec %rax
	jne .Laxpy_bulk_loop

.Laxpy_done_bulk:
	# Now handle the remainder: n % 4 elements
	# The original n was in %rdi
	mov %rdi, %rax
	and $3, %rax            # %rax = n % 4
	
	# If no remainder, we're done
	cmp $0, %rax
	jle .Laxpy_done

	# Process scalar elements
	# %rcx points to the next x element to process
	# %r8 points to the next y element to process
	# We need to convert ymm0 back to xmm for scalar ops, or use vmulsd/vaddsd

.Laxpy_scalar_loop:
	# Load scalar x
	vmovsd (%rcx), %xmm1
	# Load scalar y
	vmovsd (%r8), %xmm2
	# y = a * x + y
	vmulsd %xmm0, %xmm1, %xmm3
	vaddsd %xmm3, %xmm2, %xmm2
	# Store y
	vmovsd %xmm2, (%r8)
	
	# Advance
	add $8, %rcx
	add $8, %r8
	dec %rax
	jne .Laxpy_scalar_loop

.Laxpy_done:
	vzeroupper
	ret

	.size axpy, .-axpy
