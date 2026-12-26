	.text
	.globl histogram
	.type histogram, @function

histogram:
	# Save callee-saved registers
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	movq    %rsp, %rbp

	# Copy arguments to callee-saved registers
	# rdi = n
	# rsi = data
	# rdx = nbins
	# rcx = hist
	movq    %rsi, %r12    # r12 = data
	movq    %rcx, %r13    # r13 = hist
	movq    %rdi, %r14    # r14 = n
	movq    %rdx, %r15    # r15 = nbins

	# =====================================================
	# Phase 1: Initialize hist[0..nbins-1] to 0
	# =====================================================
	movq    %r13, %r11    # r11 = current hist pointer
	movq    %r15, %rax    # rax = counter (nbins)

	# Use a simple loop
.Linit_loop:
	testq   %rax, %rax
	jle     .Linit_done
	movq    $0, (%r11)
	addq    $8, %r11
	decq    %rax
	jmp     .Linit_loop
.Linit_done:

	# =====================================================
	# Phase 2: Process data array
	# =====================================================
	movq    %r12, %rbx    # rbx = current data pointer
	# r14 already holds n

	# --- Vector loop: process 4 elements at a time ---
.Lvec_loop_check:
	cmpq    $4, %r14
	jl      .Lremainder_check

.Lvec_loop:
	# Load 4 longs (32 bytes) from data into ymm0
	vmovdqu (%rbx), %ymm0

	# Extract the 4 indices.
	# We need to get 64-bit values out of the YMM register.
	# vpextrq in AT&T syntax for extracting to a GPR requires explicit size suffix 'q'
	# Syntax: vpextrq $imm, %ymm_src, %r64_dst
	# The error "operand size mismatch" usually indicates missing suffix or wrong operand type.
	# Let's use the explicit suffix.

	vpextrq $0, %ymm0, %rax
	vpextrq $1, %ymm0, %r8
	vpextrq $2, %ymm0, %r9
	vpextrq $3, %ymm0, %r10

	# Increment hist[rax], hist[r8], hist[r9], hist[r10]
	# We use r15 as a temporary value register and r11 as the address register.
	# r15 is callee-saved and already pushed, so it's safe to clobber.
	# r11 is caller-saved, safe to use.

	# Process index in rax
	leaq    (%r13, %rax, 8), %r11
	movq    (%r11), %r15
	addq    $1, %r15
	movq    %r15, (%r11)

	# Process index in r8
	leaq    (%r13, %r8, 8), %r11
	movq    (%r11), %r15
	addq    $1, %r15
	movq    %r15, (%r11)

	# Process index in r9
	leaq    (%r13, %r9, 8), %r11
	movq    (%r11), %r15
	addq    $1, %r15
	movq    %r15, (%r11)

	# Process index in r10
	leaq    (%r13, %r10, 8), %r11
	movq    (%r11), %r15
	addq    $1, %r15
	movq    %r15, (%r11)

	# Advance pointers and counters
	addq    $32, %rbx
	subq    $4, %r14

	cmpq    $4, %r14
	jge     .Lvec_loop

	# --- Remainder loop: process 1 element at a time ---
.Lremainder_check:
	testq   %r14, %r14
	jle     .Ldone

.Lremainder_loop:
	movq    (%rbx), %rax
	leaq    (%r13, %rax, 8), %r11
	movq    (%r11), %r15
	addq    $1, %r15
	movq    %r15, (%r11)
	addq    $8, %rbx
	decq    %r14
	testq   %r14, %r14
	jg      .Lremainder_loop

.Ldone:
	# Restore callee-saved registers
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size histogram, .-histogram
