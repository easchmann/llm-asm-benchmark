	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

# Arguments (System V ABI):
#   %rdi = tsteps
#   %rsi = n
#   %rdx = A (double *)
#   %rcx = B (double *)

# Saved registers: %r12 (callee-saved)

jacobi1d:
	# Save callee-saved register
	push	%r12

	# Preload 0.5 into %xmm0
	# 0x3fe0000000000000 is the bit pattern for 0.5
	movabs	$0x3fe0000000000000, %rax
	movq	%rax, %xmm0

	# Compute n - 1 in %r12 (loop bound: i goes up to n-2, so we loop while i < n-1)
	mov	%rsi, %r12
	dec	%r12

outer_loop:
	# Check if we still have iterations
	cmp	$1, %rdi
	jl	.Ldone

	# === Pass 1: Update B from A ===
	# B[i] = 0.5 * (A[i-1] + A[i] + A[i+1]) for i = 1 to n-2
	# Pointers start at A[1] and B[1]
	mov	%rdx, %r8
	add	$8, %r8        # r8 = &A[1]
	mov	%rcx, %r9
	add	$8, %r9        # r9 = &B[1]
	mov	$1, %r11       # i = 1

.Lpass1:
	# Load A[i-1], A[i], A[i+1]
	movsd	-8(%r8), %xmm1   # A[i-1]
	movsd	(%r8), %xmm2     # A[i]
	movsd	8(%r8), %xmm3    # A[i+1]

	# Sum
	addsd	%xmm2, %xmm1      # A[i-1] + A[i]
	addsd	%xmm3, %xmm1      # (A[i-1] + A[i]) + A[i+1]

	# Multiply by 0.5
	mulsd	%xmm0, %xmm1

	# Store to B[i]
	movsd	%xmm1, (%r9)

	# Advance
	add	$8, %r8
	add	$8, %r9
	inc	%r11

	# Loop while i < n-1
	cmp	%r12, %r11
	jb	.Lpass1

	# === Pass 2: Update A from B ===
	# A[i] = 0.5 * (B[i-1] + B[i] + B[i+1]) for i = 1 to n-2
	# Pointers start at A[1] and B[1]
	mov	%rdx, %r8
	add	$8, %r8        # r8 = &A[1]
	mov	%rcx, %r9
	add	$8, %r9        # r9 = &B[1]
	mov	$1, %r11       # i = 1

.Lpass2:
	# Load B[i-1], B[i], B[i+1]
	movsd	-8(%r9), %xmm1   # B[i-1]
	movsd	(%r9), %xmm2     # B[i]
	movsd	8(%r9), %xmm3    # B[i+1]

	# Sum
	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1

	# Multiply by 0.5
	mulsd	%xmm0, %xmm1

	# Store to A[i]
	movsd	%xmm1, (%r8)

	# Advance
	add	$8, %r8
	add	$8, %r9
	inc	%r11

	# Loop while i < n-1
	cmp	%r12, %r11
	jb	.Lpass2

	# Decrement tsteps and loop
	dec	%rdi
	jmp	outer_loop

.Ldone:
	pop	%r12
	ret

	.section .note.GNU-stack,"",@progbits
