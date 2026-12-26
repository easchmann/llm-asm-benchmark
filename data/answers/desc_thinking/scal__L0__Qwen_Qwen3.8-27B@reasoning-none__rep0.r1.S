	.text
	.globl scal
	.type scal, @function
scal:
	# System V calling convention:
	#   %rdi = n
	#   %xmm0 = a (double)
	#   %rsi = x (pointer to array of doubles)

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%rcx
	pushq	%rdx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# %r12 = n
	# %r13 = x
	movq	%rdi, %r12
	movq	%rsi, %r13

	# Build a 256-bit vector with all lanes equal to 'a' (in %xmm0)
	# Use vinsertf128 to duplicate the lower 128-bit half to the upper 128-bit half
	vmovsd	%xmm0, %xmm1
	vmovddup	%xmm1, %ymm1          # Now ymm1 has [a, a] in lower 128 bits
	vinsertf128	$1, %xmm1, %ymm1, %ymm1  # Duplicate to upper 128 bits

	# Number of full 8-element blocks
	movq	%r12, %rbx
	shrq	$3, %rbx                  # %rbx = n >> 3

	# Pointer for vector processing
	movq	%r13, %rcx

	# Loop over full blocks of 8 doubles
.Lvec_loop:
	testq	%rbx, %rbx
	jle	.Lvec_done

	vmovupd	(%rcx), %ymm0
	vmulpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx)

	addq	$64, %rcx
	decq	%rbx
	jmp	.Lvec_loop

.Lvec_done:
	# Handle the remaining n % 8 elements
	movq	%r12, %rdx
	andq	$7, %rdx                  # %rdx = n & 7

	movq	%rcx, %r14               # %r14 = pointer to remaining elements

.Lscalar_loop:
	testq	%rdx, %rdx
	jle	.Lscalar_done

	movsd	(%r14), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, (%r14)

	addq	$8, %r14
	decq	%rdx
	jmp	.Lscalar_loop

.Lscalar_done:
	# Restore registers and return
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rdx
	popq	%rcx
	popq	%rbx
	popq	%rbp
	ret

	.size scal, .-scal

	.section .note.GNU-stack,"",@progbits
