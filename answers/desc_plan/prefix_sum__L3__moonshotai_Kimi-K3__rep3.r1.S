	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n (>= 1), rsi = a, rdx = out
#
# AVX2 main loop scans 4 longs per iteration with a splatted carry in ymm2;
# scalar tail handles the last n % 4 elements.  Integer adds wrap mod 2^64,
# so the reordered SIMD scan is bit-identical to the sequential sum.
#
# Registers:
#   rax  = element index i (scale-8 addressing gives byte offsets directly)
#   r9   = n & -4, vector-loop bound
#   r8   = scalar running sum for the tail
#   r10  = tail load scratch
#   ymm0 = current block, becomes the 4 outputs
#   ymm1 = scan scratch
#   ymm2 = carry: total of all previous elements, splatted to all 4 lanes
#   ymm3 = permanent zero (for the blend step; avoids a constant pool)

prefix_sum:
	xorl	%eax, %eax			# i = 0
	movq	%rdi, %r9
	andq	$-4, %r9			# r9 = n rounded down to multiple of 4
	vpxor	%ymm2, %ymm2, %ymm2		# carry = 0 (correct if 0 blocks run)
	vpxor	%ymm3, %ymm3, %ymm3		# permanent zero
	jmp	.Lvec_test

	.p2align 4
.Lvec_loop:
	# ymm0 = [e0, e1, e2, e3] = a[i..i+3]
	vmovdqu	(%rsi,%rax,8), %ymm0
	# lane-local byte shift: [0, e0, 0, e2]
	vpslldq	$8, %ymm0, %ymm1
	# [e0, e0+e1, e2, e2+e3]
	vpaddq	%ymm1, %ymm0, %ymm0
	# splat lane 1 (lower-half prefix p = e0+e1) to all lanes
	vpermq	$0x55, %ymm0, %ymm1
	# keep only upper two qwords: [0, 0, p, p]
	# NB: AT&T order is vpblendd $imm, src2, src1, dst; imm bit set
	# selects src2.  With imm 0xF0 the high 4 dwords come from %ymm1
	# (the splat) and the low 4 dwords from %ymm3 (zeros).
	vpblendd	$0xF0, %ymm1, %ymm3, %ymm1
	# full in-block scan: [e0, e0+e1, e0+e1+e2, e0+e1+e2+e3]
	vpaddq	%ymm1, %ymm0, %ymm0
	# add carry of all previous blocks; lanes are now out[i..i+3]
	vpaddq	%ymm2, %ymm0, %ymm0
	vmovdqu	%ymm0, (%rdx,%rax,8)
	# new carry = splat of lane 3 (running grand total)
	vpermq	$0xFF, %ymm0, %ymm2
	addq	$4, %rax
.Lvec_test:
	cmpq	%r9, %rax
	jl	.Lvec_loop

	# Extract scalar carry from lane 0 (all lanes identical).
	# If the vector loop never ran, ymm2 is still zero: correct identity.
	vmovq	%xmm2, %r8
	jmp	.Ltail_test

	.p2align 4
.Ltail_loop:
	movq	(%rsi,%rax,8), %r10
	addq	%r10, %r8			# running sum += a[i]
	movq	%r8, (%rdx,%rax,8)		# out[i] = running sum
	incq	%rax
.Ltail_test:
	cmpq	%rdi, %rax
	jl	.Ltail_loop

	vzeroupper
	ret
	.size	prefix_sum, .-prefix_sum
