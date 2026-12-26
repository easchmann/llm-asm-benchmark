	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	movl $0, %eax        # set PLT bit to 0 (not needed but standard for returning double in xmm0)
	# Actually, we need to set the PLT bit for returning a double.
	# For returning a double in xmm0, we need to set bit 0 of eax? 
	# No, for x86-64 System V, returning a floating-point value in xmm0 does NOT require setting any flag in eax.
	# The PLT bit is only for returning pointers or when the caller needs to know the type? 
	# Actually, no: in the x86-64 ABI, returning a double in xmm0 does not require setting %eax.
	# Let me verify: "A return value that is not a floating point value is returned in %rax... A return value that is a floating point value is returned in %xmm0."
	# No bit needs to be set in %eax for returning a double.
	
	# Inputs: rdi = n, rsi = x
	movq %rdi, %r8        # save n in r8
	movq %rsi, %r9        # save x in r9
	
	# Load first element
	movsd (%r9), %xmm0    # xmm0 = x[0]
	
	# We'll accumulate sum of squares in xmm1
	# Actually, let's use a different approach:
	# sum_sq = 0
	# for i = 0 to n-1: sum_sq += x[i]*x[i]
	# result = sqrt(sum_sq)
	
	# Initialize sum_sq to 0
	movsd $0.0, %xmm0     # sum_sq = 0.0 (use xmm0 as accumulator)
	
	# rsi = x (pointer)
	# rdi = n (count)
	movq %r8, %rdi        # rdi = n
	movq %r9, %rsi        # rsi = x
	
	# Check if n is at least 1 (it is)
	# We'll process in batches of 4 for efficiency using SSE2
	
	# Process in chunks of 4
	movq %rdi, %rcx
	shr $2, %rcx          # rcx = n / 4 (number of 4-element chunks)
	
	# If rcx == 0, skip the loop
	cmpq $0, %rcx
	je .Ldone_main_loop
	
.Lmain_loop:
	# Load 4 doubles from x
	movsd (%rsi), %xmm1       # x[0]
	addq $8, %rsi
	movsd (%rsi), %xmm2       # x[1]
	addq $8, %rsi
	movsd (%rsi), %xmm3       # x[2]
	addq $8, %rsi
	movsd (%rsi), %xmm4       # x[3]
	addq $8, %rsi
	
	# Square each
	mulsd %xmm1, %xmm1
	mulsd %xmm2, %xmm2
	mulsd %xmm3, %xmm3
	mulsd %xmm4, %xmm4
	
	# Sum them: xmm1 + xmm2 + xmm3 + xmm4
	addsd %xmm2, %xmm1
	addsd %xmm3, %xmm1
	addsd %xmm4, %xmm1
	
	# Add to accumulator
	addsd %xmm1, %xmm0
	
	decq %rcx
	jne .Lmain_loop
	
.Ldone_main_loop:
	# Handle remaining elements (n % 4)
	movq %r8, %rcx
	andq $3, %rcx          # rcx = n % 4 (number of remaining elements)
	
	jmp .Lremainder_check
	
.Lremainder_3:
	movsd (%rsi), %xmm1
	addq $8, %rsi
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
.Lremainder_2:
	movsd (%rsi), %xmm1
	addq $8, %rsi
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
.Lremainder_1:
	movsd (%rsi), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
.Lremainder_done:
	sqrtsd %xmm0, %xmm0    # result = sqrt(sum_sq)
	ret
	
.Lremainder_check:
	cmpq $3, %rcx
	je .Lremainder_3
	cmpq $2, %rcx
	je .Lremainder_2
	cmpq $1, %rcx
	je .Lremainder_1
	# If rcx == 0, skip
	jmp .Lremainder_done

	.size nrm2, .-nrm2
	.ident "GCC: (Ubuntu) 12.2.0"
	.section .note.GNU-stack,"",@progbits
