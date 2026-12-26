	.file	"axpy.s"
	.globl	axpy
	.type	axpy, @function

axpy:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Arguments (System V AMD64 ABI):
	# %rdi  = n (long)
	# %xmm0 = a (double)
	# %rdx  = x (const double *)
	# %rcx  = y (double *)

	# Save arguments to callee-saved registers
	movq	%rdi, %r12    # r12 = n
	movq	%rdx, %r13    # r13 = x
	movq	%rcx, %r14    # r14 = y

	# Save 'a' in a callee-saved register (use r15 for the address of a stack slot, 
	# but simpler: keep it in xmm0 and copy to xmm1, but xmm1 is caller-saved.
	# Let's push the value of 'a' to preserve it, or use a callee-saved xmm?
	# XMM registers are all caller-saved in System V. So we must save it.
	# We can save it to memory.
	subq	$16, %rsp     # Allocate 16 bytes for 'a'
	movsd	%xmm0, 8(%rsp)  # Save 'a' at 8(%rsp) to align nicely

	# Compute n/2 and n%2
	movq	%r12, %rax
	shrq	%rax               # rax = n / 2
	andq	$1, %r12          # r12 = n % 2 (remainder: 0 or 1)

	# Main loop: process 2 doubles at a time
	movq	%rax, %rbx        # rbx = loop counter (n/2)

.Lmain_loop:
	testq	%rbx, %rbx
	je	.Lmain_done

	# Load 2 doubles from x
	movapd	(%r13), %xmm0
	# Load 2 doubles from y
	movapd	(%r14), %xmm3
	# Broadcast a to [a, a]
	movsd	8(%rsp), %xmm1      # %xmm1 = [a, undefined]
	movapd	%xmm1, %xmm2
	unpcklpd	%xmm1, %xmm2   # %xmm2 = [a, a]
	# Multiply x by a
	mulpd	%xmm2, %xmm0
	# Add to y
	addpd	%xmm0, %xmm3
	# Store result back to y
	movapd	%xmm3, (%r14)

	# Advance pointers by 16 bytes (2 doubles)
	addq	$16, %r13
	addq	$16, %r14
	decq	%rbx
	jmp	.Lmain_loop

.Lmain_done:
	# Handle remainder (if n is odd, process 1 more element)
	testq	%r12, %r12
	jz	.Lcleanup

	# Process single remaining element
	movsd	(%r13), %xmm0
	movsd	(%r14), %xmm3
	movsd	8(%rsp), %xmm1      # Load scalar a
	mulsd	%xmm1, %xmm0    # %xmm0 = x[0] * a
	addsd	%xmm0, %xmm3
	movsd	%xmm3, (%r14)

.Lcleanup:
	# Restore stack
	addq	$16, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	axpy, .-axpy

	.section .note.GNU-stack,"",@progbits
