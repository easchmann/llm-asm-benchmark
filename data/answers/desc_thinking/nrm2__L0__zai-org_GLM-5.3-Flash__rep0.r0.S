# double nrm2(long n, const double *x)
# Computes sqrt(sum of x[i]^2) for i in [0, n).
# Uses AVX (128-bit) vector loop plus scalar tail. No external calls.

	.text
	.globl nrm2
	.type  nrm2, @function
	.p2align 4
nrm2:
	# %rdi = n, %rsi = x
	vxorpd %xmm0, %xmm0, %xmm0        # accumulate sum of squares in %xmm0

.Lloop:
	cmpq $4, %rdi
	jb   .Ltail
	vmovupd (%rsi), %xmm1
	vmulpd  %xmm1, %xmm1, %xmm1       # x[i]^2 for 4 elements
	vaddpd  %xmm1, %xmm0, %xmm0
	addq    $32, %rsi
	subq    $4, %rdi
	jmp  .Lloop

.Ltail:
	testq %rdi, %rdi
	jz   .Ldone
	vmovsd  (%rsi), %xmm1
	vmulsd  %xmm1, %xmm1, %xmm1       # x[i]^2
	vaddsd  %xmm1, %xmm0, %xmm0
	addq    $8, %rsi
	decq    %rdi
	jmp  .Ltail

.Ldone:
	vsqrtsd %xmm0, %xmm0, %xmm0       # sqrt(sum)
	ret
	.size nrm2, .-nrm2
