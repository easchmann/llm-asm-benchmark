	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	# System V args: rdi = n, rsi = data, rdx = nbins, rcx = hist.
	# Scratch registers only (r10/r11 are caller-saved and not argument regs),
	# so nothing needs to be saved or restored.

	movq	%rdi, %r10		# keep n (rep stosq clobbers rdi/rcx)
	movq	%rcx, %r11		# keep hist base

	# ---- 1) zero the counters -------------------------------------------
	# hist is output-only and undefined on entry, so it must be cleared first.
	xorl	%eax, %eax		# fill value = 0
	movq	%r11, %rdi		# rdi = destination = hist
	movq	%rdx, %rcx		# rcx = number of qwords = nbins (>= 1)
	rep	stosq			# hist[0 .. nbins-1] = 0

	# ---- 2) accumulate the counts --------------------------------------
	movq	%r10, %rdi		# rdi = n again
	testq	%rdi, %rdi
	jle	.Ldone			# n >= 1 by contract, but stay safe

.Lloop:
	movq	(%rsi), %r8		# r8 = current data value (0 .. nbins-1)
	incq	(%r11, %r8, 8)		# hist[value]++
	addq	$8, %rsi		# next element
	decq	%rdi
	jne	.Lloop

.Ldone:
	ret

	.size	histogram, .-histogram

	.section .note.GNU-stack,"",@progbits
