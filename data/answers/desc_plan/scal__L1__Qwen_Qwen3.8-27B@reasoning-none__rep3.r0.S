	.file	"scal.s"
	.text
	.globl	scal
	.type	scal, @function
scal:
	# Parameters:
	# rdi = n
	# rsi = a (double)
	# rdx = x (double*)
	
	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	
	# Set up pointers
	movq	%rdx, %r12      # r12 = current pointer to x
	movq	%rdi, %rbx      # rbx = n (count)
	
	# Calculate end address: r13 = x + n * 8
	leaq	(0)(%rdx,%rdi,8), %r13   # r13 = end address (x + n*8)
	
	# Load scalar a into xmm0
	movsd	%fsi, %xmm0
	
	# Check if we have at least 4 elements for vector processing
	cmpq	$4, %rbx
	jl	.Lscalar_loop
	
	# Check if remaining elements >= 4
	# We'll do vector loop while we have at least 4 elements
.Lvector_loop:
	cmpq	$4, %rbx
	jl	.Lscalar_loop
	
	# Load 4 doubles (256 bits) from r12
	vmovupd	24(%r12), %ymm1
	# Multiply by broadcast of a
	# First, broadcast xmm0 to ymm0 using vunpcklpd
	vunpcklpd	%xmm0, %xmm0, %ymm0
	vmulpd	%ymm0, %ymm1, %ymm1
	# Store back
	vmovupd	%ymm1, 24(%r12)
	
	# Advance pointer by 32 bytes (4 doubles)
	addq	$32, %r12
	subq	$4, %rbx
	
	jmp	.Lvector_loop
	
.Lscalar_loop:
	# Process remaining elements (0 to 3) one at a time
	cmpq	$0, %rbx
	je	.Ldone_scalar
	
.Lscalar_iter:
	movsd	(%r12), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%r12)
	addq	$8, %r12
	decq	%rbx
	jne	.Lscalar_iter
	
.Ldone_scalar:
	# Restore callee-saved registers
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	scal, .-scal
	.section	.note.GNU-stack,"",@progbits
