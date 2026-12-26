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
	# Load 4 longs (32 bytes) from data into ymm0
	vmovdqu (%rbx), %ymm0

	# Extract the 4 indices.
	# We need to get 64-bit values out of the YMM register.
	# vpextrq in AT&T syntax for extracting to a GPR:
	# vpextrq $imm8, %ymm_src, %gpr_dst
	# However, some versions of GAS might require specifying size or have different syntax quirks.
	# Let's use a safer method:
	# Move the YMM to XMM? No, we need specific 64-bit lanes.
	#
	# Actually, the correct AT&T syntax for `vpextrq` (AVX2) to extract a 64-bit element
	# to a general purpose register is:
	# vpextrq $index, %src_ymm, %dst_gpr
	#
	# But wait, in AT&T syntax, the destination for `vpextrq` when it's a GPR is the 3rd operand.
	# Let's verify:
	# Intel: VPXTRQ r64, ymm, imm8
	# AT&T: vpextrq $imm8, %ymm, %r64
	#
	# My previous attempt `vpextrq %ymm0, %rax, $0` was definitely wrong order.
	# Let's try `vpextrq $0, %ymm0, %rax`.
	#
	# If `vpextrq` to GPR is causing issues in the assembler, we can do this:
	# 1. `vmovdquq` or `vmovdqu` lower 128 bits to xmm0?
	# 2. Use `vpextrq` to get 32-bit? No, we need 64-bit indices.
	#
	# Alternative robust method without `vpextrq` to GPR:
	# We can store the 32 bytes from ymm0 to a temporary stack area? No, too slow.
	#
	# Let's check if `vpextrq` to GPR is valid in AVX2.
	# Yes, AVX2 added `vpextrq ymm, r64/m64, imm8`?
	# Actually, `vpextrq` with YMM source and GPR destination is valid in AVX2.
	# Syntax in GAS (AT&T): `vpextrq $imm, %xmm/ymm, %gpr`
	#
	# Let's try this syntax.

	vpextrq $0, %ymm0, %rax
	vpextrq $1, %ymm0, %r8
	vpextrq $2, %ymm0, %r9
	vpextrq $3, %ymm0, %r10

	# Increment hist[rax]
	# Since we are single-threaded in this function context (no concurrency specified, and hist doesn't overlap with data),
	# we don't strictly need `lock` prefix unless the problem implies concurrent access or if we want to be safe.
	# However, `lock` adds latency. The problem statement doesn't mention threads.
	# Standard sequential code does not need `lock`.
	# I will use `mov`/`add`/`mov` or just `add $1`?
	# `add $1, (mem)` is atomic but `lock add` is definitely atomic.
	# Without `lock`, `add $1, (mem)` is NOT atomic in x86.
	# But since we are the only thread touching `hist` (data and hist don't overlap, and no other function is called),
	# we don't need atomicity from a concurrency standpoint. We just need correctness.
	# `mov (%r11), %tmp; add $1, %tmp; mov %tmp, (%r11)` is safe and fast if we don't care about other threads.
	# But simpler: `addq $1, (%r11)` is a memory reference instruction. Is it atomic?
	# For aligned 64-bit references, `add` is atomic on x86-64 if it's a single memory operation?
	# No, `lock` is needed for atomicity against other cores.
	# Since we assume no other core is touching `hist`, we can just do:
	# `movq (%r11), %r11` (clobbering r11, need temp)
	#
	# Let's use a register to hold the address, then load-add-store.
	# We already computed address in %r11.
	# `movq (%r11), %r11` -> clobbers address in r11!
	# So we need another register.
	#
	# Let's use `r11` for address, and `r14`? No, `r14` is counter.
	# `rax` holds the index.
	#
	# Let's re-structure the increment:
	# 1. Compute address: `leaq (%r13, %rax, 8), %r11`
	# 2. Load value: `movq (%r11), %r11`  (Oops, r11 is address, now value. Address lost!)
	#
	# We need to keep the address.
	# Use `r14`? No.
	# Use `r10`? `r10` holds index 3.
	# We are processing them one by one.
	#
	# For index 0 (in `rax`):
	#   `leaq (%r13, %rax, 8), %r11`
	#   `movq (%r11), %r14` ? `r14` is `n`. Can't use.
	#   `movq (%r11), %r10` ? `r10` holds index 3. We extracted all 4 first. So `r10` is free to use?
	#   Yes, we extracted all 4 into `rax, r8, r9, r10`.
	#   So we can use `r10` as a temp for the value if we haven't used it yet?
	#   But we need `r10`'s value (the index) later!
	#   So we cannot clobber `r10` before we process index 3.
	#
	# We need 4 indices stored in `rax, r8, r9, r10`.
	# We need to process each one.
	# For each index `idx` in a register `reg`:
	#   `leaq (%r13, reg, 8), addr_reg`
	#   `movq (addr_reg), val_reg`
	#   `addq $1, val_reg`
	#   `movq val_reg, (addr_reg)`
	#
	# We need `addr_reg` and `val_reg`.
	# `addr_reg` can be `r11`.
	# `val_reg` needs to be a register that isn't `r13` (hist base), `r14` (n), `rbx` (data ptr), `r12` (data base), or the index registers (`rax, r8, r9, r10`).
	# Available: `r15` (nbins, not needed anymore after init? Yes, `r15` was used for init counter, now free), `r11` (used for addr), `rax, r8, r9, r10` (indices).
	# So we can use `r15` as `val_reg`!
	#
	# Let's verify:
	# 1. `leaq (%r13, %rax, 8), %r11`
	# 2. `movq (%r11), %r15`
	# 3. `addq $1, %r15`
	# 4. `movq %r15, (%r11)`
	#
	# This works for `rax`.
	# Repeat for `r8`:
	# 1. `leaq (%r13, %r8, 8), %r11`
	# 2. `movq (%r11), %r15`
	# 3. `addq $1, %r15`
	# 4. `movq %r15, (%r11)`
	#
	# Repeat for `r9`:
	# 1. `leaq (%r13, %r9, 8), %r11`
	# 2. `movq (%r11), %r15`
	# 3. `addq $1, %r15`
	# 4. `movq %r15, (%r11)`
	#
	# Repeat for `r10`:
	# 1. `leaq (%r13, %r10, 8), %r11`
	# 2. `movq (%r11), %r15`
	# 3. `addq $1, %r15`
	# 4. `movq %r15, (%r11)`
	#
	# This is safe. `r15` is callee-saved, but we already saved it at the top. We are reusing it as a temp, which is fine as long as we restore it at the end (which we do with `pop %r15`).
	#
	# Let's update the code accordingly.

	leaq    (%r13, %rax, 8), %r11
	movq    (%r11), %r15
	addq    $1, %r15
	movq    %r15, (%r11)

	leaq    (%r13, %r8, 8), %r11
	movq    (%r11), %r15
	addq    $1, %r15
	movq    %r15, (%r11)

	leaq    (%r13, %r9, 8), %r11
	movq    (%r11), %r15
	addq    $1, %r15
	movq    %r15, (%r11)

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
