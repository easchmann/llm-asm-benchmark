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
	pushq	%rax

	# Arguments (System V AMD64 ABI):
	# %rdi  = n (long)
	# %xmm0 = a (double)
	# %rdx  = x (const double *)
	# %rcx  = y (double *)

	# Save a from %xmm0 to a general-purpose-friendly form.
	# We'll broadcast it to SSE2 registers for vector ops.

	# Save n, x, y to callee-saved regs
	movq	%rdi, %r12    # r12 = n
	movq	%rdx, %r13    # r13 = x
	movq	%rcx, %r14    # r14 = y

	# Broadcast a (from %xmm0) to %xmm2 = [a, a]
	# %xmm0 contains a in low 64 bits
	movsd	%xmm0, %xmm1      # %xmm1 = [a, undefined]
	movapd	%xmm1, %xmm2
	unpcklpd	%xmm1, %xmm2   # %xmm2 = [a, a]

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
	mulsd	%xmm1, %xmm0    # %xmm1 still holds scalar a
	addsd	%xmm0, %xmm3
	movsd	%xmm3, (%r14)

.Lcleanup:
	# Restore registers and return
	popq	%rax
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	axpy, .-axpy

	.section .note.GNU-stack,"",@progbits
