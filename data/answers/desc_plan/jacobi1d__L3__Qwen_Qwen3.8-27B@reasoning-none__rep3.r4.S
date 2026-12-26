	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

jacobi1d:
	push	%r12

	# Load 0.5 into %xmm0 (0x3fe0000000000000)
	movabs	$0x3fe0000000000000, %rax
	movq	%rax, %xmm0

	# Loop bound: i goes from 1 to n-2, so we loop while i < n-1
	mov	%rsi, %r12
	dec	%r12

outer_loop:
	cmp	$1, %rdi
	jl	.Ldone

	# === Pass 1: Update B from A ===
	mov	%rdx, %r8
	add	$8, %r8          # r8 = &A[1]
	mov	%rcx, %r9
	add	$8, %r9          # r9 = &B[1]
	mov	$1, %r11

.Lpass1:
	movsd	-8(%r8), %xmm1
	movsd	(%r8), %xmm2
	movsd	8(%r8), %xmm3

	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	mulsd	%xmm0, %xmm1

	movsd	%xmm1, (%r9)

	add	$8, %r8
	add	$8, %r9
	inc	%r11

	cmp	%r12, %r11
	jb	.Lpass1

	# === Pass 2: Update A from B ===
	mov	%rdx, %r8
	add	$8, %r8          # r8 = &A[1]
	mov	%rcx, %r9
	add	$8, %r9          # r9 = &B[1]
	mov	$1, %r11

.Lpass2:
	movsd	-8(%r9), %xmm1
	movsd	(%r9), %xmm2
	movsd	8(%r9), %xmm3

	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	mulsd	%xmm0, %xmm1

	movsd	%xmm1, (%r8)

	add	$8, %r8
	add	$8, %r9
	inc	%r11

	cmp	%r12, %r11
	jb	.Lpass2

	# Decrement tsteps
	dec	%rdi
	jmp	outer_loop

.Ldone:
	pop	%r12
	ret

	.section .note.GNU-stack,"",@progbits
