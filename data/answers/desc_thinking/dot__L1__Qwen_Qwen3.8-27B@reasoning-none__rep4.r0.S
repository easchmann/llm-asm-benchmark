	.text
	.globl dot
	.type dot, @function

dot:
	# Arguments (System V AMD64 ABI):
	#   %rdi = n
	#   %rsi = x
	#   %rdx = y
	# Return value in %xmm0

	# Initialize sum to 0.0
	pxor    %xmm0, %xmm0

	# Load n into %rcx as loop counter
	mov     %rdi, %rcx

	# If n == 0, return 0 (though spec says n >= 1)
	test    %rcx, %rcx
	jz      .Ldone

.Lloop:
	# Load x[i] and y[i]
	movsd   (%rsi), %xmm1
	add     $8, %rsi
	movsd   (%rdx), %xmm2
	add     $8, %rdx

	# Multiply
	mulsd   %xmm2, %xmm1

	# Add to sum
	addsd   %xmm1, %xmm0

	# Decrement and loop
	dec     %rcx
	jnz     .Lloop

.Ldone:
	ret
