	.globl axpy
	.text
axpy:
	# System V AMD64: rdi=n, xmm0=a, rsi=x, rdx=y
	# n (rdi) is at least 1. Process with unrolled loops for performance.
	
	# Save non-volatile registers we use
	push %rbx
	push %r12
	push %r13
	push %r14
	
	# We'll use r8 = n, r9 = x, r10 = y for pointer arithmetic
	mov %rdi, %r8
	mov %rsi, %r9
	mov %rdx, %r10
	
	# Broadcast scalar a into ymm0 (AVX)
	vbroadcastsd %xmm0, %ymm0
	
	# 8 elements per AVX loop iteration (256 bits)
	mov %r8, %r11
	shr $3, %r11          # r11 = n / 8
	test %r11, %r11
	je .Lremainder8       # if n < 8, skip AVX loop
	
	.align 16
.Lloop8:
	# Load 4 doubles from x and y
	vmovupd (%r9), %ymm1
	vmovupd (%r10), %ymm2
	
	# y = a*x + y
	vfmadd231pd %ymm1, %ymm0, %ymm2
	
	# Store back
	vmovupd %ymm2, (%r10)
	
	# Advance pointers
	add $32, %r9
	add $32, %r10
	dec %r11
	jne .Lloop8
	
	# At this point, n = r8, processed loop count = r8 - (r8 mod 8) elements.
	# Update r11 to hold remainder (0..7)
	mov %r8, %r11
	and $7, %r11
	je .Ldone            # exact multiple of 8
	
.Lremainder8:
	# Process remaining 1..7 elements. We'll use scalar and/or SSE2 (128-bit) for up to 2 and 4.
	# Select loop based on remainder.
	cmp $4, %r11
	jl .Lless4
	
	# At least 4 remain: use SSE2 (2 doubles per iteration) or 128-bit AVX? We can use 128-bit AVX but simpler: SSE2.
	# We'll process in chunks of 4, 2, or 1.
	mov %r11, %r12       # r12 = remainder
	# Try 4 at a time with one AVX-128
	cmp $4, %r12
	jl .Lcheck2
	# Do one 4-element AVX (128-bit) operation
	vmovupd (%r9), %xmm1
	vmovupd (%r10), %xmm2
	vfmadd231pd %xmm1, %xmm0, %xmm2   # xmm0 contains low 2 doubles of broadcast? Actually broadcast full ymm but using xmm128 from ymm0's lower half is fine.
	vmovupd %xmm2, (%r10)
	add $32, %r9
	add $32, %r10
	sub $4, %r12
	# Now r12 = remainder after 4
.Lcheck2:
	cmp $2, %r12
	jl .Lcheck1
	# Two elements
	vmovlpd (%r9), %xmm1
	vmovlpd (%r10), %xmm2
	# We need a*x+y for two doubles. Use SSE2:
	# Load full xmm0 broadcast (we have in %xmm0 the low 128 bits of broadcast). But for 2 elements, 
	# we can use movsd+movhpd. Simpler: load 2 doubles with movsd, then unpack.
	movsd (%r9), %xmm1
	movhpd 8(%r9), %xmm1
	movsd (%r10), %xmm2
	movhpd 8(%r10), %xmm2
	vfmadd231pd %xmm1, %xmm0, %xmm2   # xmm0 has full broadcast of a in both 64-bit lanes? Yes broadcastsd only sets upper? Actually broadcastsd fills both 64-bit lanes with a. Good.
	vmovsd %xmm2, (%r10)
	vmovhpd %xmm2, 8(%r10)
	add $16, %r9
	add $16, %r10
	sub $2, %r12
.Lcheck1:
	cmp $1, %r12
	jl .Ldone
	# One element
	movsd (%r9), %xmm1
	movsd (%r10), %xmm2
	# For scalar, use standard multiply-add
	mulsd %xmm0, %xmm1   # xmm0's low 64 bits contain a
	addsd %xmm1, %xmm2
	movsd %xmm2, (%r10)
	jmp .Ldone
	
.Lless4:
	# r11 is 1,2,3
	cmp $2, %r11
	jl .Lone
	# r11 == 2 or 3
	# Process 2
	movsd (%r9), %xmm1
	movhpd 8(%r9), %xmm1
	movsd (%r10), %xmm2
	movhpd 8(%r10), %xmm2
	vfmadd231pd %xmm1, %xmm0, %xmm2
	vmovsd %xmm2, (%r10)
	vmovhpd %xmm2, 8(%r10)
	add $16, %r9
	add $16, %r10
	sub $2, %r11
	cmp $1, %r11
	je .Lone
	jmp .Ldone
.Lone:
	# One element
	movsd (%r9), %xmm1
	movsd (%r10), %xmm2
	mulsd %xmm0, %xmm1
	addsd %xmm1, %xmm2
	movsd %xmm2, (%r10)
	
.Ldone:
	# Restore registers
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret
