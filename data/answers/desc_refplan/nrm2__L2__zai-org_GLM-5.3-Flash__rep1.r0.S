# double nrm2(long n, const double *x)
# Returns sqrt(sum_i x[i]^2).
# System V AMD64: n in rdi, x in rsi, result in xmm0.
# Assemble with: as -o nrm2.o nrm2.S && ld -shared -o libnrm2.so nrm2.o

	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# rcx = element index i, rax = n rounded down to multiple of 4
	movq	%rdi, %rax
	andq	$-4, %rax           # rax = n & -4 (vector element count)
	xorl	%ecx, %ecx          # i = 0
	vxorpd	%ymm0, %ymm0, %ymm0 # accumulator of squares = 0

.Lvec_loop:
	cmpq	%rax, %rcx          # while (i < n & -4)
	jae	.Lvec_reduce
	vmovupd	(%rsi,%rcx,8), %ymm1    # load x[i..i+3]
	vmulpd	%ymm1, %ymm1, %ymm1     # square
	vaddpd	%ymm1, %ymm0, %ymm0     # accumulate
	addq	$4, %rcx
	jmp	.Lvec_loop

.Lvec_reduce:
	# Reduce the 4 lanes of ymm0 into the low lane of xmm0.
	vperm2f128	$0x01, %ymm0, %ymm0, %ymm1  # ymm1 = high half in low half
	vaddpd	%xmm1, %xmm0, %xmm0                 # add lanes 2,3 into 0,1
	vunpckhpd	%xmm0, %xmm0, %xmm1             # xmm1 = lane 1
	vaddsd	%xmm1, %xmm0, %xmm0                 # sum lanes 0 and 1

.Lscalar_loop:
	cmpq	%rdi, %rcx          # while (i < n)
	jae	.Ldone
	vmulsd	(%rsi,%rcx,8), %xmm1, %xmm1  # xmm1 = x[i]^2 (dummy mul target)
	# recompute properly:
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	jmp	.Lscalar_loop

.Ldone:
	vsqrtsd	%xmm0, %xmm0, %xmm0  # sqrt(sum of squares)
	vzeroupper
	ret

	.size	nrm2, .-nrm2
