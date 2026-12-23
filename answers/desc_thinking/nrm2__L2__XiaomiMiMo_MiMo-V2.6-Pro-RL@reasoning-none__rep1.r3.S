	.text
	.globl nrm2
	.type nrm2, @function
nrm2:
	vxorpd  %ymm0, %ymm0, %ymm0
	vxorpd  %ymm1, %ymm1, %ymm1

	cmpq    $8, %rdi
	jl      .Lsmall

	movq    %rdi, %rcx
	andq    $-8, %rcx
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
	jmp     .Lreduce

.Lsmall:
	xorq    %rax, %rax
	cmpq    $4, %rdi
	jl      .Lreduce

	vmovups (%rsi), %ymm0
	vmulpd  %ymm0, %ymm0, %ymm0
	addq    $4, %rax

.Lreduce:
	# Reduce ymm0 to scalar in xmm2 (double precision).
	vextractf128 $1, %ymm0, %xmm1
	vaddpd   %xmm0, %xmm1, %xmm0
	vhaddpd  %xmm0, %xmm0, %xmm0     # xmm0[0] = partial sum (double)
	vmovapd  %xmm0, %xmm2            # scalar accumulator in xmm2

	cmpq    %rdi, %rax
	jge     .Ldone

.Lloop1:
	vmovsd   (%rsi,%rax,8), %xmm3
	vfmadd231sd %xmm3, %xmm3, %xmm2
	incq    %rax
	cmpq    %rdi, %rax
	jl      .Lloop1

.Ldone:
	vsqrtsd %xmm2, %xmm2, %xmm0
	vzeroupper
	ret

	.size nrm2, .-nrm2
