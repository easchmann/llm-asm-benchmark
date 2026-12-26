	.file	"dot.S"
	.text
	.globl	dot
	.type	dot, @function

dot:
	# System V ABI:
	# rdi = n (long)
	# rsi = x (const double *)
	# rdx = y (const double *)
	# Return value in xmm0

	movq	%rdi, %r8		# save n
	movq	%rsi, %rcx		# save x
	# y is already in rdx

	# Initialize accumulator
	pxor	%xmm0, %xmm0

	cmpq	$4, %r8
	jb	.Ldone_vec4

.Lvec4_loop:
	# Load 4 doubles from x (two 128-bit loads)
	movupd	(%rcx), %xmm1
	addq	$16, %rcx
	movupd	-16(%rcx), %xmm2

	# Load 4 doubles from y
	movupd	(%rdx), %xmm3
	addq	$16, %rdx
	movupd	-16(%rdx), %xmm4

	# Multiply and accumulate
	mulpd	%xmm3, %xmm1
	mulpd	%xmm4, %xmm2
	addpd	%xmm1, %xmm0
	addpd	%xmm2, %xmm0

	subq	$4, %r8
	cmpq	$4, %r8
	jae	.Lvec4_loop

	# Now handle remaining 0-3 elements
	cmpq	$0, %r8
	je	.Lend

	# If n_remaining >= 2, do one SSE step
	cmpq	$2, %r8
	jb	.Lhandle_1

	movupd	(%rcx), %xmm1
	movupd	(%rdx), %xmm2
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	subq	$2, %r8
	addq	$16, %rcx
	addq	$16, %rdx

.Lhandle_1:
	cmpq	$0, %r8
	je	.Lend
	movsd	(%rcx), %xmm1
	addq	$8, %rcx
	movsd	(%rdx), %xmm2
	addq	$8, %rdx
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

.Lend:
	# Horizontal add: sum the two doubles in xmm0
	# xmm0 = [low, high]
	# Extract high double using shufpd and then add
	movhlps	%xmm0, %xmm0	# xmm0 = [high, high]
	# Now we need to add the low part. But we lost the low part.
	# Let's do this differently.
	# Actually, movhlps takes the high 64 bits and puts them in both halves.
	# We need a different approach. Let me redo this.
	
	# Better approach for horizontal sum:
	# xmm0 has [a, b]. We want a + b.
	# Use: 
	#   shufpd $1, xmm0, xmm1  -> xmm1 = [b, a, b, a] -> actually [b, a]
	#   Then add low 64 bits of xmm0 (a) with low 64 bits of xmm1 (b)
	
	# But I need to be careful not to destroy xmm0 until I extract what I need.
	# Let me use a temporary register.
	
	# Redo from scratch for .Lend:
	# Actually, let me just use a simpler method.
	# Store xmm0 to stack, extract both halves, add.
	# Or use:
	#   movdqa xmm0, xmm1
	#   shufpd $1, xmm1, xmm1   # xmm1 = [b, a]
	#   unpcklpd xmm0, xmm0     # not helpful
	#   
	# Let me use the standard trick:
	#   xmm1 = xmm0 with halves swapped: shufpd $1
	#   Then add low 64 bits of each
	#   movd xmm0, xmm2  -> low 64 bits = a
	#   movd xmm1, xmm3  -> low 64 bits = b  
	#   addsd xmm3, xmm2 -> a+b
	#   movsd xmm2, xmm0
	
	# But movd with two XMM operands isn't valid in AT&T for older syntax?
	# Actually, movd between XMM registers is valid in SSE2+.
	# The issue in the previous code was using `movd` with wrong operand order or types.
	# In AT&T syntax: movd src, dst where both are XMM registers is fine.
	# The error was "operand type mismatch" which might have been due to something else.
	# Let me just use a different, cleaner approach.
	
	# Use:
	#   movhlps xmm0, xmm0  -> xmm0 = [high, high]
	#   But then we lost low. 
	#   
	# Actually, let me use a completely different horizontal add:
	#   addsubpd trick won't work.
	#   
	# Simplest: use two scalar extracts via memory.
	#   But we can't easily do that without stack.
	#   
	# Let me just do:
	movdqa	%xmm0, %xmm1		# xmm1 = xmm0 = [a, b]
	shufpd	$0x1, %xmm1, %xmm1	# xmm1 = [b, a]
	# Now add the low 64-bit halves
	# Extract low 64 bits of xmm0 into xmm2
	# In AT&T: `movd xmm0, xmm2` extracts low 64 bits
	# But the error said operand type mismatch. Maybe I need to be more explicit.
	# Actually, let me just use `movlpd` and `movhpd` with a stack slot, or use `dword` move.
	#
	# Alternative: use `addsd` by constructing it.
	# Let me try:
	#   movq $0, %rax
	#   movq %xmm0, %rax   # low 64 bits of xmm0
	#   movq %xmm1, %rbx   # low 64 bits of xmm1 (which is b)
	#   Then convert back to double and add.
	#   But that's complex.
	#
	# Let me just use the stack for temporary storage.
	pushq	%rax
	pushq	%rbx
	movq	%rsp, %rax		# rax points to stack top
	movlpd	%xmm0, 0(%rsp)	# store low double (a)
	movlpd	%xmm1, 8(%rsp)	# store low double of xmm1 which is b
	addsd	8(%rsp), 0(%rsp)	# a + b at 0(%rsp)
	movlpd	0(%rsp), %xmm0	# load result back into xmm0
	popq	%rbx
	popq	%rax
	ret

.Ldone_vec4:
	# n < 4, handle scalar
	cmpq	$0, %r8
	je	.Lend3
	# n is 1, 2, or 3
	cmpq	$2, %r8
	jb	.Lhandle_1b
	movupd	(%rcx), %xmm1
	movupd	(%rdx), %xmm2
	mulpd	%xmm2, %xmm1
	addpd	%xmm1, %xmm0
	subq	$2, %r8
	addq	$16, %rcx
	addq	$16, %rdx

.Lhandle_1b:
	cmpq	$0, %r8
	je	.Lend3
	movsd	(%rcx), %xmm1
	addq	$8, %rcx
	movsd	(%rdx), %xmm2
	addq	$8, %rdx
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

.Lend3:
	# Horizontal add: sum the two doubles in xmm0
	# Use stack-based approach same as above
	pushq	%rax
	pushq	%rbx
	movdqa	%xmm0, %xmm1
	shufpd	$0x1, %xmm1, %xmm1
	movlpd	%xmm0, 0(%rsp)
	movlpd	%xmm1, 8(%rsp)
	addsd	8(%rsp), 0(%rsp)
	movlpd	0(%rsp), %xmm0
	popq	%rbx
	popq	%rax
	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
