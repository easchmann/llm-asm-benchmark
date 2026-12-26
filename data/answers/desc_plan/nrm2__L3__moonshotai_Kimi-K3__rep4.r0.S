	.text
	.p2align 4
	.globl	nrm2
	.type	nrm2, @function

# double nrm2(long n, const double *x)
#   rdi = n  (>= 1)
#   rsi = x
#   returns sqrt(sum(x[i]^2)) in xmm0
#
# Register use:
#   rax        element index i
#   rcx        n16 = n & -16  (bound of 16-wide main loop)
#   rdx        n4  = n & -4   (bound of 4-wide remainder loop)
#   ymm0..3    four independent vector accumulators
#   ymm4..7    load/scratch registers
#   xmm0       final scalar sum -> sqrt -> return value
# No callee-saved registers are touched, so no prologue/epilogue is needed.

nrm2:
	# zero the four accumulators
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	# compute loop bounds
	movq	%rdi, %rcx
	andq	$-16, %rcx		# n16 = n & -16
	movq	%rdi, %rdx
	andq	$-4, %rdx		# n4  = n & -4
	xorl	%eax, %eax		# i = 0

	# ----------------------------------------------------------
	# main loop: 16 doubles per iteration, 4 independent chains
	# ----------------------------------------------------------
	cmpq	%rcx, %rax
	jae	.Lmain_done
.Lmain_loop:
	vmovupd	(%rsi,%rax,8), %ymm4
	vmovupd	32(%rsi,%rax,8), %ymm5
	vmovupd	64(%rsi,%rax,8), %ymm6
	vmovupd	96(%rsi,%rax,8), %ymm7
	vmulpd	%ymm4, %ymm4, %ymm4
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	%ymm7, %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$16, %rax
	cmpq	%rcx, %rax
	jb	.Lmain_loop
.Lmain_done:

	# ----------------------------------------------------------
	# remainder loop: 4 doubles per iteration (at most 3 times)
	# ----------------------------------------------------------
	cmpq	%rdx, %rax
	jae	.Lrem_done
.Lrem_loop:
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$4, %rax
	cmpq	%rdx, %rax
	jb	.Lrem_loop
.Lrem_done:

	# ----------------------------------------------------------
	# horizontal reduction: 4 x ymm -> scalar in xmm0 (low)
	# ----------------------------------------------------------
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = high 128 bits
	vaddpd	%xmm1, %xmm0, %xmm0		# two partial doubles
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1[0] = high double
	vaddsd	%xmm1, %xmm0, %xmm0		# full vector sum

	# ----------------------------------------------------------
	# scalar tail: 1 double per iteration (0 to 3 times)
	# ----------------------------------------------------------
	cmpq	%rdi, %rax
	jae	.Ltail_done
.Ltail_loop:
	vmovsd	(%rsi,%rax,8), %xmm4
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Ltail_loop
.Ltail_done:

	# norm = sqrt(sum of squares), return in xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
