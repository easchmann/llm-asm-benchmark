	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

jacobi1d:
	# Arguments:
	#   %rdi = tsteps
	#   %rsi = n
	#   %rdx = A
	#   %rcx = B
	#
	# We'll use:
	#   %r8  = pointer to A[i]
	#   %r9  = pointer to B[i]
	#   %r11 = counter for inner loop (i from 1 to n-2)
	#   %r12 = n - 1 (inner loop limit)
	#   %xmm0 = 0.5 constant
	#   %xmm1, %xmm2, %xmm3 = temporaries

	# Preload 0.5 into %xmm0
	movsd	.Lhalf(%rip), %xmm0

	# Compute n - 1
	mov	%rsi, %r12
	dec	%r12

outer_loop:
	cmp	$1, %rdi
	jl	.Ldone

	# === Pass 1: Update B from A ===
	# i goes from 1 to n-2
	# Start: A[i] = A + 8, B[i] = B + 8
	mov	%rdx, %r8
	add	$8, %r8        # A + 8 (i=1)
	mov	%rcx, %r9
	add	$8, %r9        # B + 8 (i=1)
	mov	$1, %r11       # i = 1

.Lpass1_loop:
	# Load A[i-1], A[i], A[i+1]
	movsd	-8(%r8), %xmm1   # A[i-1]
	movsd	(%r8), %xmm2     # A[i]
	movsd	8(%r8), %xmm3    # A[i+1]

	# Sum = A[i-1] + A[i] + A[i+1]
	addsd	%xmm2, %xmm1      # A[i-1] + A[i]
	addsd	%xmm3, %xmm1      # (A[i-1] + A[i]) + A[i+1]

	# Result = Sum * 0.5
	mulsd	%xmm0, %xmm1

	# Store to B[i]
	movsd	%xmm1, (%r9)

	# Advance pointers and counter
	add	$8, %r8
	add	$8, %r9
	inc	%r11

	# Loop while i < n-1 (i.e., %r11 < %r12)
	cmp	%r12, %r11
	jb	.Lpass1_loop

	# === Pass 2: Update A from B ===
	# Reset pointers to i=1
	mov	%rdx, %r8
	add	$8, %r8        # A + 8
	mov	%rcx, %r9
	add	$8, %r9        # B + 8
	mov	$1, %r11       # i = 1

.Lpass2_loop:
	# Load B[i-1], B[i], B[i+1]
	movsd	-8(%r9), %xmm1   # B[i-1]
	movsd	(%r9), %xmm2     # B[i]
	movsd	8(%r9), %xmm3    # B[i+1]

	# Sum = B[i-1] + B[i] + B[i+1]
	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1

	# Result = Sum * 0.5
	mulsd	%xmm0, %xmm1

	# Store to A[i]
	movsd	%xmm1, (%r8)

	# Advance
	add	$8, %r8
	add	$8, %r9
	inc	%r11

	cmp	%r12, %r11
	jb	.Lpass2_loop

	# Decrement tsteps
	dec	%rdi
	jmp	outer_loop

.Ldone:
	ret

	.section .rodata
.Lhalf:
	.long	0
	.long	0x3fe00000   # 0.5 in IEEE 754 double precision
