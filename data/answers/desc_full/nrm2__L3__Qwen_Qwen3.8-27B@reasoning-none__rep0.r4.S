	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	# double nrm2(long n, const double *x)
	# %rdi = n, %rsi = x
	# Return: %xmm0 = sqrt(sum(x[i]^2))

	# Save callee-saved register
	pushq   %rbx
	movq    %rdi, %rbx        # %rbx = n (remaining count)

	# Initialize scalar accumulator to zero
	movsd   $0.0, %xmm0       # %xmm0 = 0.0

	# Check if we have at least 4 elements
	cmpq    $4, %rbx
	jl      .Ltail

.Lmain_loop:
	# Load 4 doubles (unaligned) into %xmm1
	movupd  (%rsi), %xmm1
	# Square each element: %xmm1 = [x0^2, x1^2, x2^2, x3^2]
	mulpd   %xmm1, %xmm1

	# We need to horizontally sum the 4 elements of %xmm1 into %xmm0.
	# Use a horizontal addition approach with SSE2.
	
	# %xmm1 = [a, b, c, d] where a=x0^2, b=x1^2, c=x2^2, d=x3^2
	# First, add lanes: [a+b, c+d]
	# Add %xmm1 to itself with shift? No, we need pairwise.
	# Let's do:
	# shufpd to get [c, d, a, b] in %xmm2
	shufpd  $0x1, %xmm1, %xmm2    # %xmm2 = [c, d, a, b]
	addpd   %xmm2, %xmm1          # %xmm1 = [a+c, b+d, a+c, b+d]
	
	# Now we have [a+c, b+d] in the low two elements of %xmm1.
	# We want to add these two and add to %xmm0.
	# Extract the low two: they are [a+c, b+d]
	# Add them together:
	shufpd  $1, %xmm1, %xmm2      # %xmm2 = [b+d, a+c, b+d, a+c]
	addpd   %xmm2, %xmm1          # %xmm1 = [a+c+b+d, a+c+b+d, ...]
	
	# Now the low double in %xmm1 is the sum of all 4 squares.
	# Add it to %xmm0.
	addsd   %xmm1, %xmm0

	# Advance pointer and decrement count
	addq    $32, %rsi
	subq    $4, %rbx

	# Continue if we have at least 4 more
	cmpq    $4, %rbx
	jge     .Lmain_loop

.Ltail:
	# Process remaining elements (0, 1, 2, or 3) one by one
	testq   %rbx, %rbx
	jle     .Ldo_sqrt

.Ltail_loop:
	movsd   (%rsi), %xmm1
	mulsd   %xmm1, %xmm1
	addsd   %xmm1, %xmm0
	addq    $8, %rsi
	decq    %rbx
	jne     .Ltail_loop

.Ldo_sqrt:
	sqrtsd  %xmm0, %xmm0

	popq    %rbx
	ret

	.size nrm2, .-nrm2
