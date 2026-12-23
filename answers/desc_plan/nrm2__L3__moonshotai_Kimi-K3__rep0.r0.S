	.text
	.globl	nrm2
	.type	nrm2, @function

# double nrm2(long n, const double *x)
#   %rdi = n (>= 1), %rsi = x
#   returns sqrt(sum_{i=0}^{n-1} x[i]^2) in %xmm0
#
# Register use (all caller-saved, no stack usage):
#   %rax = e       = x + 8*n        (end pointer, one past the last element)
#   %rcx = limit16 = e - 128        (16-double blocks startable while p <= rcx)
#   %rdx = limit4  = e - 32         (4-double block startable while p <= rdx)
#   %rsi = p                        (cursor, advanced 128 / 32 / 8 bytes)
#   %ymm0-%ymm3 = accumulators      (four independent add chains)
#   %ymm4-%ymm7 = load/square temporaries
#   %xmm0 = reduction/scalar accumulator, then result
#   %xmm1 = reduction scratch, %xmm4 = scalar loop temporary
nrm2:
	leaq	(%rsi,%rdi,8), %rax	# e = x + 8*n
	vxorpd	%ymm0, %ymm0, %ymm0	# zero the four accumulators
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	movq	%rax, %rcx
	subq	$128, %rcx		# limit16 = e - 128 (compared only, never loaded)
	movq	%rax, %rdx
	subq	$32, %rdx		# limit4  = e - 32  (compared only, never loaded)

# ---- main loop: 16 doubles (4 x ymm) per iteration -----------------------
	cmpq	%rcx, %rsi		# enter only while p <= limit16 (unsigned)
	ja	.Lmain_done
	.p2align 4
.Lmain_loop:
	vmovupd	(%rsi), %ymm4		# elements i+0 ..i+3
	vmovupd	32(%rsi), %ymm5		# elements i+4 ..i+7
	vmovupd	64(%rsi), %ymm6		# elements i+8 ..i+11
	vmovupd	96(%rsi), %ymm7		# elements i+12..i+15
	vmulpd	%ymm4, %ymm4, %ymm4	# square each lane
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	%ymm7, %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0	# four independent accumulation chains
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$128, %rsi		# p += 16 doubles
	cmpq	%rcx, %rsi
	jbe	.Lmain_loop
.Lmain_done:				# 0..15 elements remain

# ---- remainder loop A: 4 doubles per iteration (0..3 trips) --------------
	cmpq	%rdx, %rsi		# enter only while p <= limit4
	ja	.LloopA_done
.LloopA:
	vmovupd	(%rsi), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rsi		# p += 4 doubles
	cmpq	%rdx, %rsi
	jbe	.LloopA
.LloopA_done:				# 0..3 elements remain

# ---- horizontal reduction: ymm0..ymm3 -> low lane of xmm0 ----------------
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0	# ymm0 = lane totals P0..P3
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# xmm0 = [P0+P2, P1+P3]
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0	# low lane = P0+P1+P2+P3

# ---- remainder loop B: 1 double per iteration (0..3 trips) ---------------
	cmpq	%rax, %rsi		# loop while p < e
	jae	.LloopB_done
.LloopB:
	vmovsd	(%rsi), %xmm4
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	addq	$8, %rsi		# p += 1 double
	cmpq	%rax, %rsi
	jb	.LloopB
.LloopB_done:				# p == e: all n elements consumed

# ---- epilogue -------------------------------------------------------------
	vsqrtsd	%xmm0, %xmm0, %xmm0	# sqrt(sum of squares)
	vzeroupper
	ret
	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
