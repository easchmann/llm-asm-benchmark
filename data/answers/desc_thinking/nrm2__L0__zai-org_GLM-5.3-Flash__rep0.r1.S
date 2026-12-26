# double nrm2(long n, const double *x)
# Computes sqrt(sum of x[i]^2) for i in [0, n).
# Uses AVX (256-bit, 4 doubles per iteration) vector loop plus scalar tail.
# No external calls.

	.text
	.globl nrm2
	.type  nrm2, @function
	.p2align 4
nrm2:
	# %rdi = n, %rsi = x
	vxorpd %xmm0, %xmm0, %xmm0        # clear accumulator (upper lanes zeroed too)

.Lloop:
	cmpq $4, %rdi
	jb   .Ltail
	vmovupd (%rsi), %ymm1             # load 4 doubles
	vmulpd  %ymm1, %ymm1, %ymm1       # square them
	vaddpd  %ymm1, %ymm0, %ymm0       # accumulate
	addq    $32, %rsi
	subq    $4, %rdi
	jmp  .Lloop

.Ltail:
	testq %rdi, %rdi
	jz   .Lreduce
	vmovsd  (%rsi), %xmm1
	vmulsd  %xmm1, %xmm1, %xmm1       # x[i]^2
	vaddsd  %xmm1, %xmm0, %xmm0
	addq    $8, %rsi
	decq    %rdi
	jmp  .Ltail

.Lreduce:
	# Reduce the 4 lanes of %ymm0 down to one scalar sum.
	vextractf128 $1, %ymm0, %xmm1     # high two lanes
	vaddpd  %xmm1, %xmm0, %xmm0       # add high pair into low pair
	vunpckhpd %xmm0, %xmm0, %xmm1     # get the second double of %xmm0
	vaddsd  %xmm1, %xmm0, %xmm0       # total sum in %xmm0
	vsqrtsd %xmm0, %xmm0, %xmm0       # sqrt(sum)
	ret
	.size nrm2, .-nrm2
