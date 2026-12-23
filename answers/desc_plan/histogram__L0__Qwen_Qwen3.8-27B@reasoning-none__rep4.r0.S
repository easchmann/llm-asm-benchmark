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

	movq    %rbp, %rsp

	# Copy arguments to callee-saved registers
	movq    %rsi, %r12    # r12 = data
	movq    %rcx, %r13    # r13 = hist
	movq    %rdi, %r14    # r14 = n
	movq    %rdx, %r15    # r15 = nbins

	# =====================================================
	# Phase 1: Initialize hist[0..nbins-1] to 0
	# =====================================================
	movq    %r13, %r11    # r11 = current hist pointer
	movq    %r15, %rax    # rax = counter (nbins)

	.jmp_if_init_zero:
	jmp     .Linit_loop_check

.Linit_loop:
	movq    $0, (%r11)
	addq    $8, %r11
	decq    %rax

.Linit_loop_check:
	testq   %rax, %rax
	jnz     .Linit_loop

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
	# Load 4 longs (32 bytes) from data
	vmovdqu %ymm0, (%rbx)

	# Extract the 4 indices
	vpextrq %rax, %ymm0, 0
	vpextrq %r8,  %ymm0, 1
	vpextrq %r9,  %ymm0, 2
	vpextrq %r10, %ymm0, 3

	# Increment hist[rax]
	leaq    (%r13, %rax, 8), %r11
	lock    addq $1, (%r11)

	# Increment hist[r8]
	leaq    (%r13, %r8, 8), %r11
	lock    addq $1, (%r11)

	# Increment hist[r9]
	leaq    (%r13, %r9, 8), %r11
	lock    addq $1, (%r11)

	# Increment hist[r10]
	leaq    (%r13, %r10, 8), %r11
	lock    addq $1, (%r11)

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
	lock    addq $1, (%r11)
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
