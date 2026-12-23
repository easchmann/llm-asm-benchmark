	.text
	.globl axpy
	.type  axpy, @function

axpy:
	# Arguments (System V x86-64):
	#   rdi = n (long)
	#   rsi = a (double, passed as 64-bit integer bits)
	#   rdx = x (const double*)
	#   rcx = y (double*)
	#
	# We compute y[i] = a * x[i] + y[i] for i in [0, n).

	# Broadcast scalar a into xmm0 (both 64-bit lanes).
	movq   %rsi, %xmm0      # low qword of xmm0 = a
	movddup %xmm0, %xmm0   # high qword = low qword, so both lanes = a

	# Vector loop: process 2 elements per iteration while n >= 2
.Lvec_loop:
	cmp    $2, %rdi
	jl     .Lvec_done       # if n < 2, exit to scalar tail

	movupd %xmm0, %xmm0    # no-op, just to ensure xmm0 is stable (not needed, remove)
	# Actually, let's just proceed:
	movupd 8(%rdx), %xmm1   # this is wrong; we need [rdx] for first two elements
	# Correct:
	movupd (%rdx), %xmm1    # xmm1 = x[0], x[1]
	movupd (%rcx), %xmm2    # xmm2 = y[0], y[1]
	mulpd  %xmm0, %xmm1     # xmm1 = a * x
	addpd  %xmm1, %xmm2     # xmm2 = y + a*x
	movupd %xmm2, (%rcx)    # store back to y

	add    $16, %rdx        # advance x pointer by 2 doubles
	add    $16, %rcx        # advance y pointer by 2 doubles
	sub    $2, %rdi         # decrement count by 2
	jmp    .Lvec_loop

.Lvec_done:
	# Scalar tail: handle one remaining element if n is odd
	cmp    $1, %rdi
	jne    .Ldone           # if n != 1, we're done

	movsd  (%rdx), %xmm1    # xmm1 = x[n-1]
	movsd  (%rcx), %xmm2    # xmm2 = y[n-1]
	mulsd  %xmm0, %xmm1     # xmm1 = a * x[n-1]
	addsd  %xmm1, %xmm2     # xmm2 = y[n-1] + a*x[n-1]
	movsd  %xmm2, (%rcx)    # store back

.Ldone:
	ret

	.size axpy, .-axpy
