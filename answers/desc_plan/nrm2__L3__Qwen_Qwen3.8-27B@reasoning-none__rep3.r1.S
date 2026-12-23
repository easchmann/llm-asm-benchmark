	.text
	.globl nrm2
	.type nrm2, @function
nrm2:
	# Arguments: rdi = n, rsi = x
	# Save callee-saved registers we will use
	pushq %rbx
	pushq %r12
	pushq %r13

	# Setup registers
	movq %rdi, %rbx      # rbx = n
	# r12 will be used as counter in loop, or we can use r13
	movq %rbx, %r12      # r12 = count
	# r13 = pointer
	lea 0(,%rsi,1), %r13 # r13 = x pointer

	# Initialize accumulator to zero
	pxor %xmm0, %xmm0

.Lloop_check:
	cmpq $2, %r12
	jb .Ltail

.Lmain_loop:
	# Load 2 doubles from r13
	movupd (%r13), %xmm1
	# Square
	mulpd %xmm1, %xmm1
	# Add to accumulator
	addpd %xmm1, %xmm0
	# Advance pointer
	addq $16, %r13
	# Decrement count by 2
	subq $2, %r12
	# Check if we can continue
	cmpq $2, %r12
	jb .Ltail
	jmp .Lmain_loop

.Ltail:
	testq %r12, %r12
	jz .Lfinalize

	# Process one element
	movsd (%r13), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0

.Lfinalize:
	# Square root
	sqrtsd %xmm0, %xmm0

	# Restore registers
	popq %r13
	popq %r12
	popq %rbx

	# Return value in xmm0
	ret
	.size nrm2, .-nrm2
