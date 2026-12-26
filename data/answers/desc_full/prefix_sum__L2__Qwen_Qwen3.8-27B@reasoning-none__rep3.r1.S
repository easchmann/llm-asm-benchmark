	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# Arguments (System V AMD64 ABI):
	# rdi = n
	# rsi = a
	# rdx = out

	# Check for small n to handle edge cases
	testq	%rdi, %rdi
	jle	L_done

	pushq	%rbx
	pushq	%r12

	movq	%rsi, %rbx		# rbx = a
	movq	%rdx, %rcx		# rcx = out
	movq	%rdi, %r12		# r12 = n
	movq	$0, %r11		# r11 = running prefix sum

L_loop:
	movq	(%rbx), %rax		# rax = a[i]
	addq	%r11, %rax		# rax = carry + a[i]
	movq	%rax, (%rcx)		# out[i] = rax
	movq	%rax, %r11		# carry = rax
	addq	$8, %rbx
	addq	$8, %rcx
	decq	%r12
	jne	L_loop

L_done:
	popq	%r12
	popq	%rbx
	ret

	.size prefix_sum, .-prefix_sum

	.section .note.GNU-stack,"",@progbits
