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
	movq   %rsi, %xmm0
	movddup %xmm0, %xmm0

	# Vector loop: process 2 elements per iteration while n >= 2
.Lvec_loop:
	cmp    $2, %rdi
	jl     .Lvec_done

	movupd (%rdx), %xmm1
	movupd (%rcx), %xmm2
	mulpd  %xmm0, %xmm1
	addpd  %xmm1, %xmm2
	movupd %xmm2, (%rcx)

	add    $16, %rdx
	add    $16, %rcx
	sub    $2, %rdi
	jmp    .Lvec_loop

.Lvec_done:
	# Scalar tail: handle one remaining element if n is odd
	cmp    $1, %rdi
	jne    .Ldone

	movsd  (%rdx), %xmm1
	movsd  (%rcx), %xmm2
	mulsd  %xmm0, %xmm1
	addsd  %xmm1, %xmm2
	movsd  %xmm2, (%rcx)

.Ldone:
	ret

	.size axpy, .-axpy
