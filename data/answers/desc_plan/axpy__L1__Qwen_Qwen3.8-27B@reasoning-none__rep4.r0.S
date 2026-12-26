	.text
	.globl axpy
	.type axpy, @function

axpy:
	# Arguments:
	# rdi = n
	# rsi = a (double as pointer to a single double? No, in System V, doubles are passed in xmm0)
	# Wait, the problem statement says:
	# "System V calling convention"
	# For x86-64 System V, floating point arguments are passed in XMM registers.
	# The signature is: void axpy(long n, double a, const double *x, double *y)
	# Order of arguments:
	# 1. long n -> rdi
	# 2. double a -> xmm0
	# 3. const double *x -> rsi
	# 4. double *y -> rdx
	#
	# Let's re-verify the register mapping for System V AMD64 ABI:
	# Integer/pointer args:
	# 1st: rdi
	# 2nd: rsi
	# 3rd: rdx
	# 4th: rcx
	# 5th: r8
	# 6th: r9
	#
	# Floating point args:
	# 1st: xmm0
	# 2nd: xmm1
	# etc.
	#
	# The arguments are:
	# 1. long n (integer)
	# 2. double a (floating point)
	# 3. const double *x (pointer)
	# 4. double *y (pointer)
	#
	# So:
	# n is in rdi
	# a is in xmm0
	# x is in rsi
	# y is in rdx
	#
	# Wait, the plan assumed:
	# rdi: n
	# rsi: a (double). Scalar multiplier. -> This is wrong for System V.
	# rdx: x
	# rcx: y
	#
	# Correction:
	# n -> rdi
	# a -> xmm0
	# x -> rsi
	# y -> rdx
	#
	# So I need to adjust my register usage.
	# I will use:
	# rdi: count (n)
	# rsi: pointer to x
	# rdx: pointer to y
	# xmm0: holds 'a'
	#
	# For the vector part:
	# ymm0: broadcast of 'a'
	#
	# Let's re-plan registers:
	# rdi: count
	# rsi: x_ptr
	# rdx: y_ptr
	#
	# Steps:
	# 1. Save xmm0? No, we can use it directly. But we need to broadcast it to ymm0.
	# 2. Move n from rdi to a counter register. Let's use rax or rcx.
	#    Actually, we can use rdi as the counter itself if we don't need it later, but rdi is clobbered?
	#    Caller-saved registers: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11.
	#    So I can freely use rax, rcx, rdx, rsi, rdi.
	#
	# Let's use:
	# rdi: count (n)
	# rsi: x_ptr
	# rdx: y_ptr
	#
	# Wait, if I use rdx for y_ptr, I can't use it for anything else.
	#
	# Plan:
	# 1. Load 'a' from xmm0.
	# 2. Broadcast xmm0 to ymm0 for vector ops.
	# 3. Set up pointers: rsi = x, rdx = y.
	# 4. Count = rdi.
	# 5. Vector loop: while count >= 4
	# 6. Scalar loop: while count > 0
	# 7. Return.

	# 1. Broadcast a to ymm0
	vbroadcastsd ymm0, xmm0

	# 2. Setup pointers and count
	# rsi already has x
	# rdx already has y
	# rdi has n

	# 3. Vector Loop (AVX, 4 doubles per iteration)
	# We need to check if rdi >= 4
	# We can use a loop with a counter.
	# Let's use rcx as a temporary for the loop or just decrement rdi.
	# Since rdi is caller-saved, we can modify it.

vector_loop:
	cmpq $4, %rdi
	jl scalar_loop  # If n < 4, jump to scalar loop

	# Load 4 doubles from x (rsi)
	vmovupd ymm1, (%rsi)

	# Load 4 doubles from y (rdx)
	vmovupd ymm2, (%rdx)

	# Multiply x by a
	vmulpd ymm1, ymm0

	# Add y
	vaddpd ymm1, ymm2

	# Store result to y
	vmovupd (%rdx), ymm1

	# Advance pointers
	addq $32, %rsi
	addq $32, %rdx

	# Decrease count
	subq $4, %rdi

	# Check if we still have >= 4
	cmpq $4, %rdi
	jge vector_loop

	# Fall through to scalar loop if there are 0, 1, 2, or 3 left

scalar_loop:
	cmpq $0, %rdi
	jle done

	# Scalar SSE loop
	# Load x[0]
	movsd xmm1, (%rsi)

	# Load y[0]
	movsd xmm2, (%rdx)

	# Multiply x by a (xmm0 holds a)
	mulsd xmm1, xmm0

	# Add y
	addsd xmm1, xmm2

	# Store to y
	movsd (%rdx), xmm1

	# Advance pointers
	addq $8, %rsi
	addq $8, %rdx

	# Decrease count
	decq %rdi

	# Check if more
	cmpq $0, %rdi
	jg scalar_loop

done:
	vzeroupper  # Clear YMM state to avoid frequency throttling when mixing AVX and SSE
	ret

	.size axpy, .-axpy
	.section .note.GNU-stack,"",@progbits
