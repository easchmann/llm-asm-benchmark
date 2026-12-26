	.text
	.globl nrm2
	.type nrm2, @function
nrm2:
	vxorpd  %ymm0, %ymm0, %ymm0      # accumulator 0 (4 doubles)
	vxorpd  %ymm1, %ymm1, %ymm1      # accumulator 1 (4 doubles)

	cmpq    $8, %rdi
	jl      .Lscalar_setup

	# ---- process 8 doubles per iteration ----
	movq    %rdi, %rcx
	andq    $-8, %rcx                # rcx = n & ~7  (largest multiple of 8 <= n)
	xorq    %rax, %rax

.Lloop8:
	vmovups  (%rsi,%rax,8),  %ymm2
	vmovups  32(%rsi,%rax,8), %ymm3
	vfmadd231pd %ymm2, %ymm2, %ymm0
	vfmadd231pd %ymm3, %ymm3, %ymm1
	addq    $8, %rax
	cmpq    %rcx, %rax
	jl      .Lloop8

	vaddpd  %ymm1, %ymm0, %ymm0
	jmp     .Ltail

	# ---- fewer than 8 elements total: process 4 if possible ----
.Lscalar_setup:
	movq    %rdi, %rcx
	xorq    %rax, %rax
	cmpq    $4, %rdi
	jl      .Ltail2

	vmovups (%rsi), %ymm0
	vmulpd  %ymm0, %ymm0, %ymm0
	addq    $4, %rax

.Ltail2:
	# fall through to scalar tail with rax = number of processed elements,
	# ymm0 holding the running sum of squares.

.Ltail:
	# Sum the ymm0 into a scalar accumulator in xmm2
	vextractf128 $1, %ymm0, %xmm1
	vaddpd  %xmm0, %xmm1, %xmm0      # now 2 doubles in xmm0
	vhaddpd %xmm0, %xmm0, %xmm0      # xmm0[0] = sum so far
	vmovsd  %xmm0, %xmm2

	cmpq    %rdi, %rax
	jge     .Ldone

.Lloop1:
	vmovsd  (%rsi,%rax,8), %xmm3
	vfmadd231sd %xmm3, %xmm3, %xmm2
	incq    %rax
	cmpq    %rdi, %rax
	jl      .Lloop1

.Ldone:
	vsqrtsd %xmm2, %xmm2, %xmm0
	vzeroupper
	ret

	.size nrm2, .-nrm2
