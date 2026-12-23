	.text
	.globl scal
	.type scal, @function

scal:
	# Inputs: rdi = n, rsi = x, xmm0 = a
	# We'll use rcx as a counter for the vector part
	
	# Save n for later
	movq	%rdi, %r8	# r8 = n
	
	# Compute vector portion count: n & ~3
	movq	%r8, %rcx
	andq	$-4, %rcx	# rcx = number of elements in vector part
	
	# Broadcast a to ymm1
	vbroadcastsd	%xmm0, %ymm1	# ymm1 = a in all 4 lanes
	
	# Vector loop: rcx is count of doubles, process 4 at a time
	# rcx is multiple of 4, so iterations = rcx/4
	
	# Actually, let's use rcx as a byte offset or element count.
	# Let me use rcx as element count (multiple of 4).
	
.Lvec_loop:
	testq	%rcx, %rcx
	jle	.Lscalar_start
	
	# Load 4 doubles from (rsi)
	vmovupd	(%rsi), %ymm0
	vmulpd	%ymm1, %ymm0
	vmovupd	%ymm0, (%rsi)
	
	# Advance: 4 doubles = 32 bytes
	addq	$32, %rsi
	subq	$4, %rcx
	jmp	.Lvec_loop
	
.Lscalar_start:
	# r8 = n, rsi = current position (x + 4*(n/4)*8)
	# Remaining elements: n - 4*(n/4) = n % 4
	# But we need to track how many we've done in vector part.
	
	# Let's compute remaining = n - (original r8 & ~3)... 
	# Actually, simpler: remaining = n & 3
	movq	%r8, %rcx
	andq	$3, %rcx	# rcx = remaining elements (0-3)
	
	# For each remaining element: x[i] *= a
	# a is in xmm0
	
.Lscalar_loop:
	testq	%rcx, %rcx
	jle	.Ldone
	
	vmovsd	(%rsi), %xmm1
	vmulsd	%xmm0, %xmm1
	vmovsd	%xmm1, (%rsi)
	
	addq	$8, %rsi
	decq	%rcx
	jmp	.Lscalar_loop
	
.Ldone:
	vzeroupper
	ret
