```txt```: (see code block)

```asm
# double nrm2(long n, const double *x)
# Returns sqrt(sum of x[i]^2).
# System V AMD64: n in rdi, x in rsi, result in xmm0.

	.text
	.globl nrm2
nrm2:
	# rdi = n, rsi = x
	vxorpd	%ymm0, %ymm0, %ymm0        # accumulator = 0

	# rax = n & -4  (largest multiple of 4 <= n)
	movq	%rdi, %rax
	andq	$-4, %rax
	xorq	%rcx, %rcx                     # i = 0 (always, scalar loop needs it)
	testq	%rax, %rax
	je	.Lscalar                       # n < 4: skip vector loop

.Lvector:
	vmovupd	(%rsi,%rcx,8), %ymm1           # load x[i..i+3]
	vmulpd	%ymm1, %ymm1, %ymm1            # square them
	vaddpd	%ymm1, %ymm0, %ymm0            # accumulate
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvector

	# Reduce 4 lanes of ymm0 into low lane of xmm0:
	vextractf128	$1, %ymm0, %xmm1       # xmm1 = lanes 2,3
	vaddpd	%xmm1, %xmm0, %xmm0            # xmm0 = [l0+l2, l1+l3]
	vunpckhpd	%xmm0, %xmm0, %xmm1        # xmm1 = lane1 (l1+l3)
	vaddsd	%xmm1, %xmm0, %xmm0            # xmm0 = total sum of squares

.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone
.Lscalar_loop:
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	cmpq	%rdi, %rcx
	jb	.Lscalar_loop

.Ldone:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret
```
