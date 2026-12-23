	.text
	.globl dot
	.type dot, @function
dot:
	# System V ABI arguments:
	#   rdi = long n            (n >= 1)
	#   rsi = const double *x
	#   rdx = const double *y
	# Return value in xmm0 (double).

	# Four ymm accumulators (each holds 4 doubles)
	vpxor   %ymm0, %ymm0, %ymm0
	vpxor   %ymm1, %ymm1, %ymm1
	vpxor   %ymm2, %ymm2, %ymm2
	vpxor   %ymm3, %ymm3, %ymm3

	movq    %rdi, %r8              # r8 = current remaining element count

	cmpq    $16, %r8
	jb      .Lrest                 # if n < 16 skip the big loop

	movq    %r8, %rcx
	shrq    $4, %rcx               # number of 16-element blocks

.Lloop16:
	# block of 4 doubles (elements 0..3)
	vmovupd (%rsi), %ymm4
	vmovupd (%rdx), %ymm5
	vmulpd  %ymm4, %ymm5, %ymm4
	vaddpd  %ymm4, %ymm0, %ymm0

	# block (elements 4..7)
	vmovupd 32(%rsi), %ymm4
	vmovupd 32(%rdx), %ymm5
	vmulpd  %ymm4, %ymm5, %ymm4
	vaddpd  %ymm4, %ymm1, %ymm1

	# block (elements 8..11)
	vmovupd 64(%rsi), %ymm4
	vmovupd 64(%rdx), %ymm5
	vmulpd  %ymm4, %ymm5, %ymm4
	vaddpd  %ymm4, %ymm2, %ymm2

	# block (elements 12..15)
	vmovupd 96(%rsi), %ymm4
	vmovupd 96(%rdx), %ymm5
	vmulpd  %ymm4, %ymm5, %ymm4
	vaddpd  %ymm4, %ymm3, %ymm3

	addq    $128, %rsi
	addq    $128, %rdx
	decq    %rcx
	jnz     .Lloop16

	# Fold four accumulators into one
	vaddpd  %ymm1, %ymm0, %ymm0
	vaddpd  %ymm2, %ymm0, %ymm0
	vaddpd  %ymm3, %ymm0, %ymm0

	# remaining = n & 15
	andq    $15, %r8
	movq    %r8, %rcx
	jmp     .Lrest_common

.Lrest:
	movq    %r8, %rcx              # rcx = n (whole input, no 16-block was consumed)

.Lrest_common:
	# rcx = number of elements still to consume

	# --- 4-element chunks --------------------------------------------
	cmpq    $4, %rcx
	jb      .Lscalar

	movq    %rcx, %r9
	shrq    $2, %r9                # number of 4-element chunks

.Lloop4:
	vmovupd (%rsi), %ymm4
	vmovupd (%rdx), %ymm5
	vmulpd  %ymm4, %ymm5, %ymm4
	vaddpd  %ymm4, %ymm0, %ymm0

	addq    $32, %rsi
	addq    $32, %rdx
	decq    %r9
	jnz     .Lloop4

	andq    $3, %rcx               # leftover 0..3 elements

.Lscalar:
	testq   %rcx, %rcx
	jz      .Lreduce

.Lloop1:
	vmovsd  (%rsi), %xmm4
	vmovsd  (%rdx), %xmm5
	vmulsd  %xmm4, %xmm5, %xmm4
	vaddsd  %xmm4, %xmm0, %xmm0    # accumulate into lane 0 only

	addq    $8, %rsi
	addq    $8, %rdx
	decq    %rcx
	jnz     .Lloop1

.Lreduce:
	# ymm0 = [a0, a1, a2, a3]
	vextractf128 $1, %ymm0, %xmm1   # xmm1 = [a2, a3]
	vaddpd  %xmm1, %xmm0, %xmm0     # xmm0 = [a0+a2, a1+a3]
	vpermilpd $1, %xmm0, %xmm1      # xmm1 = [a1+a3, a0+a2]
	vaddsd  %xmm1, %xmm0, %xmm0     # xmm0[0] = full sum

	vzeroupper
	ret
