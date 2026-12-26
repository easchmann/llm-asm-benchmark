	.text
	.globl dot
	.type dot, @function
dot:
	# System V ABI arguments:
	# rdi = long n
	# rsi = const double *x
	# rdx = const double *y
	pushq   %rbp
	movq    %rsp, %rbp

	# Initialize accumulators
	vpxor   %ymm0, %ymm0, %ymm0   # acc0 (4 doubles)
	vpxor   %ymm2, %ymm2, %ymm2   # acc1 (4 doubles)
	vpxor   %ymm4, %ymm4, %ymm4   # acc2 (4 doubles)
	vpxor   %ymm6, %ymm6, %ymm6   # acc3 (4 doubles)

	# Check if there are at least 16 elements for the main loop
	cmpq    $16, %rdi
	jb      .Lremain4_loop_entry

	# Main loop: process 16 doubles per iteration (4 ymm accumulators)
	movq    %rdi, %rcx            # rcx = counter
	shrq    $4, %rcx              # rcx = n / 16 iterations

.Lmain_loop:
	vmovupd (%rsi), %ymm8
	vmovupd (%rdx), %ymm9
	vmulpd  %ymm8, %ymm9, %ymm9
	vaddpd  %ymm9, %ymm0, %ymm0

	vmovupd 32(%rsi), %ymm8
	vmovupd 32(%rdx), %ymm9
	vmulpd  %ymm8, %ymm9, %ymm9
	vaddpd  %ymm9, %ymm2, %ymm2

	vmovupd 64(%rsi), %ymm8
	vmovupd 64(%rdx), %ymm9
	vmulpd  %ymm8, %ymm9, %ymm9
	vaddpd  %ymm9, %ymm4, %ymm4

	vmovupd 96(%rsi), %ymm8
	vmovupd 96(%rdx), %ymm9
	vmulpd  %ymm8, %ymm9, %ymm9
	vaddpd  %ymm9, %ymm6, %ymm6

	addq    $128, %rsi
	addq    $128, %rdx
	decq    %rcx
	jnz     .Lmain_loop

	# Reduce ymm accumulators to a single ymm in ymm0
	vaddpd  %ymm2, %ymm0, %ymm0
	vaddpd  %ymm4, %ymm0, %ymm0
	vaddpd  %ymm6, %ymm0, %ymm0

	# Now handle remaining elements (n % 16)
	# We need to continue processing 4 at a time.
	andq    $15, %rdi             # rdi = n % 16
	jz      .Lfinal_reduce

.Lremain4_loop_entry:
	# Process remaining elements 4 at a time
	movq    %rdi, %rcx
	shrq    $2, %rcx
	jz      .Lscalar_remainder

.Lremain4_loop:
	vmovupd (%rsi), %ymm8
	vmovupd (%rdx), %ymm9
	vmulpd  %ymm8, %ymm9, %ymm9
	vaddpd  %ymm9, %ymm0, %ymm0

	addq    $32, %rsi
	addq    $32, %rdx
	decq    %rcx
	jnz     .Lremain4_loop

.Lscalar_remainder:
	andq    $3, %rdi
	jz      .Lfinal_reduce

.Lscalar_loop:
	vmovsd  (%rsi), %xmm8
	vmovsd  (%rdx), %xmm9
	vmulsd  %xmm8, %xmm9, %xmm9
	vaddsd  %xmm9, %xmm0, %xmm0

	addq    $8, %rsi
	addq    $8, %rdx
	decq    %rdi
	jnz     .Lscalar_loop

.Lfinal_reduce:
	# Horizontal reduction of ymm0 to xmm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd  %xmm1, %xmm0, %xmm0
	vhaddpd %xmm0, %xmm0, %xmm0

	vzeroupper
	leave
	ret
