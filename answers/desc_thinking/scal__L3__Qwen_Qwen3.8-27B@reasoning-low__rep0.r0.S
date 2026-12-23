	.globl scal
	.type scal, @function
scal:
	# rdi = n, xmm0 = a, rsi = x
	# n >= 1

	# Broadcast a to all 4 lanes of ymm1
	vbroadcastsd %xmm0, %ymm1

	# Set up loop variables
	movq    %rsi, %r8       # r8 = x pointer
	movq    %rdi, %rcx      # rcx = n (for division)
	andq    $3, %rdi        # rdi = n % 4 (remainder)
	shrq    $2, %rcx        # rcx = n / 4 (main loop count)

	# Main loop: 4 doubles per iteration
.Lloop:
	testq   %rcx, %rcx
	je      .Ltail
	vmulpd  (%r8), %ymm1, %ymm0
	vmovupd %ymm0, (%r8)
	addq    $32, %r8
	decq    %rcx
	jmp     .Lloop

	# Tail: handle remaining 0-3 elements
.Ltail:
	testq   %rdi, %rdi
	je      .Ldone
.Ltail_loop:
	vmulsd  (%r8), %xmm1, %xmm0
	movsd   %xmm0, (%r8)
	addq    $8, %r8
	decq    %rdi
	jne     .Ltail_loop

.Ldone:
	vzeroupper
	ret
	.size scal, .-scal
