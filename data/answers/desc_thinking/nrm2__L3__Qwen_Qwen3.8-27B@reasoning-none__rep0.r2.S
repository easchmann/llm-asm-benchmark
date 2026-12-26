	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	# rdi = n, rsi = x (pointer to array of doubles)
	# Save n and x
	movq %rdi, %r8        # r8 = n
	movq %rsi, %r9        # r9 = x
	
	# Initialize sum_sq to 0.0 in xmm0
	xorpd %xmm0, %xmm0   # xmm0 = 0.0
	
	# Process main loop in chunks of 4
	# rcx = number of 4-element chunks
	movq %r8, %rcx
	shr $2, %rcx          # rcx = n / 4
	
	cmpq $0, %rcx
	je .Lskip_main_loop
	
.Lmain_loop:
	# Load 4 doubles
	movsd (%r9), %xmm1
	movsd 8(%r9), %xmm2
	movsd 16(%r9), %xmm3
	movsd 24(%r9), %xmm4
	addq $32, %r9
	
	# Square each
	mulsd %xmm1, %xmm1
	mulsd %xmm2, %xmm2
	mulsd %xmm3, %xmm3
	mulsd %xmm4, %xmm4
	
	# Sum them
	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1
	addsd %xmm4, %xmm1
	
	# Add to accumulator
	addsd %xmm1, %xmm0
	
	decq %rcx
	jne .Lmain_loop
	
.Lskip_main_loop:
	# Handle remaining elements
	movq %r8, %rcx
	andq $3, %rcx         # rcx = n % 4
	
	cmpq $3, %rcx
	jne .Lnot_3
	
	# Process 3 remaining
	movsd (%r9), %xmm1
	movsd 8(%r9), %xmm2
	movsd 16(%r9), %xmm3
	addq $24, %r9
	mulsd %xmm1, %xmm1
	mulsd %xmm2, %xmm2
	mulsd %xmm3, %xmm3
	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1
	addsd %xmm1, %xmm0
	jmp .Lno_remainder
	
.Lnot_3:
	cmpq $2, %rcx
	jne .Lnot_2
	
	# Process 2 remaining
	movsd (%r9), %xmm1
	movsd 8(%r9), %xmm2
	addq $16, %r9
	mulsd %xmm1, %xmm1
	mulsd %xmm2, %xmm2
	addsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	jmp .Lno_remainder
	
.Lnot_2:
	cmpq $1, %rcx
	jne .Lno_remainder
	
	# Process 1 remaining
	movsd (%r9), %xmm1
	addq $8, %r9
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	
.Lno_remainder:
	# Compute square root
	sqrtsd %xmm0, %xmm0
	
	ret

	.size nrm2, .-nrm2
	.section .note.GNU-stack,"",@progbits
