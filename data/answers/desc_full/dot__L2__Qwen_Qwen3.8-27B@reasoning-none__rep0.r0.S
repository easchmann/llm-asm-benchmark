	.file	"dot.S"
	.text
	.globl	dot
	.type	dot, @function
dot:
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$16, %rsp
	
	# Load arguments
	# %rdi = n
	# %rsi = x
	# %rdx = y
	
	movq	%rdi, %rcx		# save n in rcx (loop counter)
	
	# We'll use SSE2 to process 2 doubles at a time.
	# Sum accumulator: %xmm0
	
	xorpd	%xmm0, %xmm0		# initialize sum to 0.0
	
	# Process the bulk in chunks of 2
	# We need n to be even to process in pairs.
	# Handle odd case first.
	
	# Check if n is odd
	movq	%rcx, %rax
	andq	$1, %rax
	jz	.Lodd_done
	# If odd, process the first element
	movapd	%xmm1, (%rsi)		# xmm1 = x[0]
	movapd	%xmm2, (%rdx)		# xmm2 = y[0]
	mulpd	%xmm2, %xmm1		# xmm1 = x[0] * y[0]
	addpd	%xmm1, %xmm0		# xmm0 += x[0] * y[0]
	addq	$8, %rsi			# x += 8
	addq	$8, %rdx			# y += 8
	decq	%rcx			# n--
.Lodd_done:
	
	# Now n is even, process in chunks of 2
	# Loop while n >= 2
	movq	%rcx, %rax
	shr	$1, %rax			# rax = n/2 (number of pairs to process)
	
	cmpq	$0, %rax
	jle	.Ldone
	
	# We can unroll a bit, but let's keep it simple with a basic loop.
	# Process each pair: load 2 doubles from x, 2 from y, multiply, add to sum.
	
.Lloop:
	movapd	%xmm1, (%rsi)		# xmm1 = x[2*i], x[2*i+1]
	movapd	%xmm2, (%rdx)		# xmm2 = y[2*i], y[2*i+1]
	mulpd	%xmm2, %xmm1		# xmm1 = element-wise product
	addpd	%xmm1, %xmm0		# xmm0 += product
	addq	$16, %rsi			# x += 16
	addq	$16, %rdx			# y += 16
	decq	%rax
	jnz	.Lloop
	
.Ldone:
	# Now we need to sum the two elements in xmm0
	# Extract the low double
	unpcklpd	%xmm0, %xmm0		# xmm0 = [sum_lo + sum_lo, 0] ... wait, no
	# Actually, unpcklpd duplicates the lower two doubles.
	# Let me use a different approach.
	
	# Use shufpd to get both elements in one register, then add.
	# Or simply: extract low and high doubles and add.
	
	# Let's use: 
	# movlpd to get low double into another register
	# Actually, simpler: use unpcklpd
	
	unpcklpd	%xmm0, %xmm0		# xmm0 = [low, low] where low = sum[0]+sum[1]? No.
	
	# Wait, let me reconsider. unpcklpd %xmm0, %xmm0 takes the lower two doubles from both operands and interleaves them.
	# If xmm0 = [a, b] (a is low, b is high), then unpcklpd xmm0, xmm0 gives [a, a, b, b] but in an XMM register it's 128 bits so [a, b, a, b]? No, that's 256 bits.
	
	# For 128-bit: unpcklpd takes the lower 64 bits of each operand. So unpcklpd %xmm0, %xmm0 = [a, a] where a is the low double. That's not what we want.
	
	# Better approach: 
	# movhpd to extract high double, or use shufpd.
	
	# Let's use: 
	# shufpd to reorder, then add.
	
	# Actually, the simplest is:
	# Extract low and high and add.
	
	movapd	%xmm1, %xmm0		# save current xmm0
	# Get the high double: we can use shufpd with a specific mask
	
	# shufpd: xmm0 = [x[1], x[0], x[1], x[0]] with the right mask
	# We want to add element 0 and element 1.
	
	# Use: shufpd $0x1, %xmm0, %xmm0  -> this would give [x[1], x[0], x[1], x[0]]
	# Then addpd would give [x[1]+x[1], x[0]+x[0], ...] which is wrong.
	
	# Let me just use scalar extraction.
	
	# Actually, a clean way:
	# unpckhpd %xmm0, %xmm1  -> xmm1 = [x[1], x[1]]
	# unpcklpd %xmm0, %xmm0  -> xmm0 = [x[0], x[0]]
	# addpd %xmm1, %xmm0     -> xmm0 = [x[0]+x[1], x[0]+x[1]]
	# Then the low double is the answer.
	
	movapd	%xmm1, %xmm0
	unpckhpd	%xmm0, %xmm1		# xmm1 = [high, high]
	unpcklpd	%xmm0, %xmm0		# xmm0 = [low, low]
	addpd	%xmm1, %xmm0		# xmm0 = [low+high, low+high]
	
	# Return value in %xmm0 (low double is the result)
	
	addq	$16, %rsp
	popq	%rbp
	retq
	
	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
