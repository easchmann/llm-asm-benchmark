# GNU assembler, AT&T syntax, x86-64 Linux, System V calling convention
# void sort8(long n, long *a)
# Sort each block of 8 consecutive 64-bit signed integers in place.
# n is a positive multiple of 8.

	.text
	.globl sort8
	.type sort8, @function

sort8:
	# Arguments:
	#   rdi = n (total number of long elements, multiple of 8)
	#   rsi = a (pointer to array)

	# Save callee-saved registers we will use
	pushq %rbx      # loop counter
	pushq %r12      # data element 7 (a[7])
	pushq %r13      # temporary for min/max swaps

	# Set up loop: rbx = n / 8 = number of blocks
	movq %rdi, %rbx
	shrq $3, %rbx

	# rsi already points to a[0]

.L_loop:
	# Load 8 elements into registers:
	# rax  = a[0]
	# rcx  = a[1]
	# rdx  = a[2]
	# r8   = a[3]
	# r9   = a[4]
	# r10  = a[5]
	# r11  = a[6]
	# r12  = a[7]
	movq  (%rsi),   %rax
	movq  8(%rsi),  %rcx
	movq  16(%rsi), %rdx
	movq  24(%rsi), %r8
	movq  32(%rsi), %r9
	movq  40(%rsi), %r10
	movq  48(%rsi), %r11
	movq  56(%rsi), %r12

	# --- Sorting network for 8 elements ---
	# Elements are in: rax(0), rcx(1), rdx(2), r8(3), r9(4), r10(5), r11(6), r12(7)
	# We use r13 as a temporary for min/max operations.
	# A min/max of (X, Y) -> X=min, Y=max:
	#   mov  %tmp, X
	#   cmp  X, Y
	#   cmovg X, Y     # if X > Y, X = Y
	#   cmovge Y, %tmp # if X >= Y, Y = X_orig

	# Stage 1: Sort adjacent pairs (0,1), (2,3), (4,5), (6,7)
	# Pair (0,1): rax, rcx
	movq  %rax, %r13
	cmpq  %rax, %rcx
	cmovg %rcx, %rax
	cmovge %r13, %rcx

	# Pair (2,3): rdx, r8
	movq  %rdx, %r13
	cmpq  %rdx, %r8
	cmovg %r8, %rdx
	cmovge %r13, %r8

	# Pair (4,5): r9, r10
	movq  %r9, %r13
	cmpq  %r9, %r10
	cmovg %r10, %r9
	cmovge %r13, %r10

	# Pair (6,7): r11, r12
	movq  %r11, %r13
	cmpq  %r11, %r12
	cmovg %r12, %r11
	cmovge %r13, %r12

	# Stage 2: Sort distance-2 pairs (0,2), (1,3), (4,6), (5,7)
	# Pair (0,2): rax, rdx
	movq  %rax, %r13
	cmpq  %rax, %rdx
	cmovg %rdx, %rax
	cmovge %r13, %rdx

	# Pair (1,3): rcx, r8
	movq  %rcx, %r13
	cmpq  %rcx, %r8
	cmovg %r8, %rcx
	cmovge %r13, %r8

	# Pair (4,6): r9, r11
	movq  %r9, %r13
	cmpq  %r9, %r11
	cmovg %r11, %r9
	cmovge %r13, %r11

	# Pair (5,7): r10, r12
	movq  %r10, %r13
	cmpq  %r10, %r12
	cmovg %r12, %r10
	cmovge %r13, %r12

	# Stage 3: Merge halves - sort distance-4 pairs (0,4), (1,5), (2,6), (3,7)
	# Pair (0,4): rax, r9
	movq  %rax, %r13
	cmpq  %rax, %r9
	cmovg %r9, %rax
	cmovge %r13, %r9

	# Pair (1,5): rcx, r10
	movq  %rcx, %r13
	cmpq  %rcx, %r10
	cmovg %r10, %rcx
	cmovge %r13, %r10

	# Pair (2,6): rdx, r11
	movq  %rdx, %r13
	cmpq  %rdx, %r11
	cmovg %r11, %rdx
	cmovge %r13, %r11

	# Pair (3,7): r8, r12
	movq  %r8, %r13
	cmpq  %r8, %r12
	cmovg %r12, %r8
	cmovge %r13, %r12

	# Stage 4: Final adjustments - (1,4), (2,5), (3,6)
	# Pair (1,4): rcx, r9
	movq  %rcx, %r13
	cmpq  %rcx, %r9
	cmovg %r9, %rcx
	cmovge %r13, %r9

	# Pair (2,5): rdx, r10
	movq  %rdx, %r13
	cmpq  %rdx, %r10
	cmovg %r10, %rdx
	cmovge %r13, %r10

	# Pair (3,6): r8, r11
	movq  %r8, %r13
	cmpq  %r8, %r11
	cmovg %r11, %r8
	cmovge %r13, %r11

	# Stage 5: Final - (1,2), (5,6)
	# Pair (1,2): rcx, rdx
	movq  %rcx, %r13
	cmpq  %rcx, %rdx
	cmovg %rdx, %rcx
	cmovge %r13, %rdx

	# Pair (5,6): r10, r11
	movq  %r10, %r13
	cmpq  %r10, %r11
	cmovg %r11, %r10
	cmovge %r13, %r11

	# --- Store sorted results back ---
	movq  %rax,  (%rsi)
	movq  %rcx,  8(%rsi)
	movq  %rdx,  16(%rsi)
	movq  %r8,   24(%rsi)
	movq  %r9,   32(%rsi)
	movq  %r10,  40(%rsi)
	movq  %r11,  48(%rsi)
	movq  %r12,  56(%rsi)

	# Advance pointer and decrement counter
	addq $64, %rsi
	decq %rbx
	jne  .L_loop

	# Restore callee-saved registers
	popq %r13
	popq %r12
	popq %rbx

	ret
	.size sort8, .-sort8
