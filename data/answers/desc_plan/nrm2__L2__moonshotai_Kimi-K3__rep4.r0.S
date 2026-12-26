	.text
	.globl	nrm2
	.type	nrm2, @function

# double nrm2(long n, const double *x)
#   rdi = n (>= 1), rsi = base pointer x
#   returns ||x||_2 = sqrt(sum_i x[i]^2) in xmm0
#
# Register allocation:
#   rdi           n (unchanged, used as final loop bound)
#   rsi           x (unchanged, all loads via (%rsi,%rax,8))
#   rax           i, element index
#   rcx           L16 = n & -16  (bound of 16-wide loop)
#   rdx           L4  = n & -4   (bound of 4-wide loop)
#   ymm0..ymm3    four independent vector accumulators
#   ymm4, ymm5    load/square scratch
#   xmm0          running scalar sum after reduction; return value
#
# Leaf function: no callee-saved registers touched, no stack used.

nrm2:
	movq	%rdi, %rcx
	andq	$-16, %rcx		# rcx = L16 = largest multiple of 16 <= n
	movq	%rdi, %rdx
	andq	$-4, %rdx		# rdx = L4  = largest multiple of 4  <= n
	xorl	%eax, %eax		# i = 0

	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator 0
	vxorpd	%ymm1, %ymm1, %ymm1	# accumulator 1
	vxorpd	%ymm2, %ymm2, %ymm2	# accumulator 2
	vxorpd	%ymm3, %ymm3, %ymm3	# accumulator 3

#----------------------------------------------------------------------
# Loop A: 16 elements (4 x ymm) per iteration; covers [0, L16)
#----------------------------------------------------------------------
.LloopA:
	cmpq	%rcx, %rax
	jae	.LdoneA
	vmovupd	0(%rsi,%rax,8), %ymm4	# x[i+0 .. i+3]
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	32(%rsi,%rax,8), %ymm5	# x[i+4 .. i+7]
	vmulpd	%ymm5, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmovupd	64(%rsi,%rax,8), %ymm4	# x[i+8 .. i+11]
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2
	vmovupd	96(%rsi,%rax,8), %ymm5	# x[i+12 .. i+15]
	vmulpd	%ymm5, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$16, %rax
	jmp	.LloopA
.LdoneA:
	# merge the four accumulator chains into ymm0
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

#----------------------------------------------------------------------
# Loop B: 4 elements (1 x ymm) per iteration; covers [L16, L4)
#----------------------------------------------------------------------
.LloopB:
	cmpq	%rdx, %rax
	jae	.LdoneB
	vmovupd	0(%rsi,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
	jmp	.LloopB
.LdoneB:

	# horizontal reduction: ymm0 -> scalar sum in low double of xmm0
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = lanes 2,3
	vaddpd	%xmm1, %xmm0, %xmm0		# xmm0 = (l0+l2, l1+l3)
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 low = xmm0 high
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0 low = total

#----------------------------------------------------------------------
# Loop C: scalar tail; covers [L4, n), i.e. n & 3 elements
#----------------------------------------------------------------------
.LloopC:
	cmpq	%rdi, %rax
	jae	.LdoneC
	vmovsd	0(%rsi,%rax,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1		# x[i]^2
	vaddsd	%xmm1, %xmm0, %xmm0		# running sum
	addq	$1, %rax
	jmp	.LloopC
.LdoneC:

	vsqrtsd	%xmm0, %xmm0, %xmm0		# sqrt(sum of squares)
	vzeroupper				# avoid AVX/SSE transition penalty
	ret

	.size	nrm2, .-nrm2

	.section .note.GNU-stack,"",@progbits
