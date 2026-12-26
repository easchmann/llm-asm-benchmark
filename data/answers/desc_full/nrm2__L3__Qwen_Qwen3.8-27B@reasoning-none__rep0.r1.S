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
	
	# Initialize accumulator to zero
	pxor    %xmm0, %xmm0
	
	# Check if we have at least 4 elements
	cmpq    $4, %rbx
	jl      .Ltail
	
.Lmain_loop:
	# Load 4 doubles (unaligned)
	movupd  (%rsi), %xmm1
	# Square each element
	mulpd   %xmm1, %xmm1
	# Add to accumulator
	addpd   %xmm1, %xmm0
	
	# Advance pointer and decrement count
	addq    $32, %rsi
	subq    $4, %rbx
	
	# Continue if we have at least 4 more
	cmpq    $4, %rbx
	jge     .Lmain_loop
	
.Ltail:
	# Process remaining elements (0, 1, 2, or 3)
	cmpq    $1, %rbx
	jl      .Ldo_sqrt
	
	# Process 1 element
	movsd   (%rsi), %xmm1
	mulsd   %xmm1, %xmm1
	addsd   %xmm1, %xmm0
	addq    $8, %rsi
	subq    $1, %rbx
	
	cmpq    $1, %rbx
	jl      .Ldo_sqrt
	
	# Process 1 element
	movsd   (%rsi), %xmm1
	mulsd   %xmm1, %xmm1
	addsd   %xmm1, %xmm0
	addq    $8, %rsi
	subq    $1, %rbx
	
	cmpq    $1, %rbx
	jl      .Ldo_sqrt
	
	# Process 1 element
	movsd   (%rsi), %xmm1
	mulsd   %xmm1, %xmm1
	addsd   %xmm1, %xmm0
	addq    $8, %rsi
	subq    $1, %rbx
	
.Ldo_sqrt:
	# Horizontal sum of the 4 doubles in %xmm0
	# %xmm0 = [a, b, c, d] (lanes 0,1,2,3)
	
	# Copy %xmm0 to %xmm1
	movapd  %xmm0, %xmm1
	
	# shufpd $1: select lanes [1,0,1,0]
	# %xmm1 = [b, a, d, c]
	shufpd  $1, %xmm1, %xmm1
	
	# Add: %xmm0 = [a+b, a+b, c+d, c+d]
	addpd   %xmm1, %xmm0
	
	# Now we need to add lane 0 and lane 2
	# movhlps moves high 64 bits of source to low 64 bits of dest
	# movhlps %xmm0, %xmm1: %xmm1 low 64 = %xmm0 high 64 = [c+d, c+d]
	# Wait, that's not right. Let me think again.
	# After addpd: %xmm0 = [a+b, a+b, c+d, c+d]
	# We want to add (a+b) + (c+d)
	# Use shufpd to permute: we want to get lane 2 into lane 0 position
	# shufpd $0x11 (17) would reverse all lanes: [c+d, c+d, a+b, a+b]
	# But we can use a simpler approach:
	
	# Use movhlps to extract high 64 bits into low 64 bits of a temp
	# movhlps is: movhlps src, dst -> dst[63:0] = src[127:64]
	# So: movhlps %xmm0, %xmm1 -> %xmm1[63:0] = %xmm0[127:64] = [c+d, c+d]
	#     %xmm1[127:64] is unchanged (garbage)
	# Then addpd %xmm1, %xmm0: %xmm0[63:0] = %xmm0[63:0] + %xmm1[63:0] = (a+b) + (c+d)
	#                         %xmm0[127:64] = %xmm0[127:64] + %xmm1[127:64] (doesn't matter)
	
	movhlps %xmm0, %xmm1
	addpd   %xmm1, %xmm0
	
	# Now %xmm0[63:0] = a+b+c+d
	# Take square root of the first double
	sqrtsd  %xmm0, %xmm0
	
	popq    %rbx
	ret

	.size nrm2, .-nrm2
