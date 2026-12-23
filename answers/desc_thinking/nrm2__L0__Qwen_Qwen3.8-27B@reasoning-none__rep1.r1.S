	.text
	.globl nrm2
	.type nrm2, @function
nrm2:
	pushq	%rbp
	movq	%rsp, %rbp
	# Arguments: %rdi = n, %rsi = x (double pointer)
	# Return value in %xmm0 (sqrt result)

	# Check if n == 0 (though problem says n >= 1, handle edge case)
	movq	%rdi, %rcx
	testq	%rcx, %rcx
	je	.Ldone

	# Initialize sum to 0.0
	# Use a temporary to hold zero, or just set xmm0
	movsd	.Lzero(%rip), %xmm0

	# Loop over elements, scalar approach
.Lloop_start:
	movq	%rcx, %rax
	sall	$3, %rax		# rax = rcx * 8 (byte offset)
	movsd	(%rsi,%rax), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	decq	%rcx
	jne	.Lloop_start

	sqrtsd	%xmm0, %xmm0

.Ldone:
	popq	%rbp
	ret

	.size nrm2, .-nrm2

	.section .rodata
	.align 8
.Lzero:
	.long 0x00000000
	.long 0x00000000

	.section .note.GNU-stack,"",@progbits
