	.file	"scal.s"
	.text
	.globl	scal
	.type	scal, @function
scal:
	# Parameters:
	# rdi = n (long)
	# rsi = a (double, passed in memory at 8(%rsp) or in rsi? 
	#       Actually for double in System V: passed in xmm0 if in register, 
	#       but the signature says double a, which is passed in xmm0 in the C ABI.
	#       Wait, the problem says:
	#       void scal(long n, double a, double *x)
	#       System V ABI:
	#       int/long args: rdi, rsi, rdx...
	#       float/double args: xmm0, xmm1...
	#       
	#       So:
	#       arg1: long n    -> rdi
	#       arg2: double a  -> xmm0
	#       arg3: double *x -> rsi (since it's a pointer, it goes in rsi)
	#
	# Wait, the previous code assumed:
	# rdi = n
	# rsi = a (double)
	# rdx = x (double*)
	#
	# This is WRONG for System V ABI on x86-64.
	# The correct mapping is:
	# n  -> rdi
	# a  -> xmm0
	# x  -> rsi
	#
	# Let me re-read the problem statement carefully.
	# "void scal(long n, double a, double *x)"
	# System V calling convention for x86-64:
	# Integer/pointer args: rdi, rsi, rdx, rcx, r8, r9
	# Floating point args: xmm0, xmm1, ...
	#
	# So:
	# rdi  = n
	# xmm0 = a
	# rsi  = x

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	
	# Set up pointers
	movq	%rsi, %r12      # r12 = current pointer to x
	movq	%rdi, %rbx      # rbx = n (count)
	
	# Calculate end address: r13 = x + n * 8
	leaq	(0)(%rsi,%rdi,8), %r13   # r13 = end address (x + n*8)
	
	# Load scalar a into xmm1 (xmm0 holds a already, but let's keep it in xmm0)
	# xmm0 already contains a
	
	# Broadcast a to ymm0 for vector operations
	# Use vbroadcastsd or vunpcklpd
	# vbroadcastsd is cleaner
	vbroadcastsd	%xmm0, %ymm0
	
	# Check if we have at least 4 elements for vector processing
	cmpq	$4, %rbx
	jl	.Lscalar_loop
	
.Lvector_loop:
	cmpq	$4, %rbx
	jl	.Lscalar_loop
	
	# Load 4 doubles (256 bits) from r12
	vmovupd	(%r12), %ymm1
	# Multiply by broadcast of a
	vmulpd	%ymm0, %ymm1, %ymm1
	# Store back
	vmovupd	%ymm1, (%r12)
	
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
