	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# rdi = n
	# rsi = a
	# rdx = out

	# Initialize
	xorl	%r11d, %r11d   # s = 0
	movq	%rsi, %r9       # r9 = pointer to a
	movq	%rdx, %r10      # r10 = pointer to out
	movq	%rdi, %rcx      # rcx = n

	# Check if we can enter the unrolled loop (n >= 2)
	cmpq	$2, %rcx
	jb	.Lremainder       # if n < 2, jump to remainder

.Lmain_loop:
	# Process 2 elements at a time
	# First element
	movq	(%r9), %rax     # rax = a[i]
	addq	%rax, %r11      # s = s + a[i]
	movq	%r11, (%r10)   # out[i] = s
	addq	$8, %r9         # next a
	addq	$8, %r10        # next out

	# Second element
	movq	(%r9), %rax     # rax = a[i+1]
	addq	%rax, %r11      # s = s + a[i+1]
	movq	%r11, (%r10)   # out[i+1] = s
	addq	$8, %r9         # next a
	addq	$8, %r10        # next out

	subq	$2, %rcx        # n -= 2
	cmpq	$2, %rcx
	jge	.Lmain_loop       # if n >= 2, continue

.Lremainder:
	# Handle remaining 0 or 1 elements
	cmpq	$0, %rcx
	je	.Ldone             # if n == 0, done

.Lrem_loop:
	movq	(%r9), %rax     # rax = a[i]
	addq	%rax, %r11      # s = s + a[i]
	movq	%r11, (%r10)   # out[i] = s
	addq	$8, %r9         # next a
	addq	$8, %r10        # next out
	decq	%rcx            # n -= 1
	cmpq	$0, %rcx
	jne	.Lrem_loop        # if n > 0, continue

.Ldone:
	ret

	.size prefix_sum, .-prefix_sum
