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
	# Load 4 longs (32 bytes) from data
	vmovdqu %ymm0, (%rbx)

	# Extract the 4 indices. 
	# vpextrq with 64-bit register destination requires explicit sizing in AT&T
	# Actually, the issue is that `vpextrq` expects the first operand to be a 64-bit GPR.
	# In AT&T syntax, `vpextrq` with GPR destination: `vpextrq %src_ymm, %dst_gpr, imm`
	# The error "operand size mismatch" often occurs if the assembler doesn't infer the size correctly 
	# or if the mnemonic form is ambiguous.
	# Let's try `vpextrq %ymm0, %rax, $0`. 
	# Standard AT&T: `vpextrq %k, %src, %dst` is for AVX-512.
	# For AVX2: `vpextrq %dst, %src, %imm8`
	# The error suggests the assembler saw `vpextrq %rax, %ymm0, 0` and got confused.
	# Correct AT&T order: `vpextrq %ymm0, %rax, $0`? No.
	# Intel syntax: `VPXTRQ r64, ymm, imm`
	# AT&T syntax: `vpextrq $imm, %ymm, %r64`? Or `vpextrq %ymm, %r64, $imm`?
	# Gas usually accepts: `vpextrq %ymm0, %rax, $0` might be interpreted as 128-bit extract?
	# Let's check gas manual. 
	# "vpextrq" can be used to extract a 64-bit element from a YMM register to a GPR.
	 # Syntax: `vpextrq %src_ymm, %dst_gpr, %imm8`
	# Let's verify the operand order in gas.
	# In AT&T: `op src, dst`
	# So: `vpextrq %ymm0, %rax, $0`
	# Let's try that.

	vpextrq %ymm0, %rax, $0
	vpextrq %ymm0, %r8,  $1
	vpextrq %ymm0, %r9,  $2
	vpextrq %ymm0, %r10, $3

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
