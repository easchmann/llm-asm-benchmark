	.file	"trmv.S"
	.text
	.globl	trmv
	.type	trmv, @function

#
# void trmv(long n, const double *L, const double *x, double *y);
#
#   rdi = n   (>= 1)
#   rsi = L   (row-major, row i starts at L + 8*n*i; only j <= i is valid)
#   rdx = x
#   rcx = y   (output only)
#
# No stack frame needed; only caller-saved registers are used.
#
trmv:
	xorl	%r8d, %r8d			# i = 0 (row index)

.Lrow_loop:
	cmpq	%rdi, %r8
	jae	.Ldone				# i >= n -> done

	leaq	1(%r8), %r10			# r10 = i + 1 = entries of row i to use
	movq	%r10, %r11
	andq	$-4, %r11			# r11 = (i+1) & ~3  (vector part length)

	vxorpd	%ymm0, %ymm0, %ymm0		# accumulator 0
	vxorpd	%ymm1, %ymm1, %ymm1		# accumulator 1
	xorl	%r9d, %r9d			# j = 0

	movq	%r11, %rax
	andq	$-8, %rax			# length of the 8-wide part
	jz	.Lvec4

	# 8 columns per iteration, two independent accumulators
.Lvec8_loop:
	vmovupd	   (%rsi,%r9,8), %ymm2
	vmulpd	   (%rdx,%r9,8), %ymm2, %ymm2
	vmovupd	 32(%rsi,%r9,8), %ymm3
	vmulpd	 32(%rdx,%r9,8), %ymm3, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$8, %r9
	cmpq	%rax, %r9
	jb	.Lvec8_loop

	# possible remaining 4-wide chunk (i+1 may be 4 mod 8)
.Lvec4:
	cmpq	%r11, %r9
	jae	.Lreduce			# nothing left in the vector part
	vmovupd	   (%rsi,%r9,8), %ymm2
	vmulpd	   (%rdx,%r9,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	addq	$4, %r9				# r9 == r11 now

.Lreduce:
	# fold the two ymm accumulators and reduce to a scalar in xmm0[0]
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0		# [a0+a2, a1+a3]
	vmovhlps %xmm0, %xmm0, %xmm2		# xmm2[0] = a1+a3
	vaddsd	%xmm2, %xmm0, %xmm0		# scalar sum

	# scalar tail: columns j = r11 .. i
.Lscalar_loop:
	cmpq	%r10, %r9
	jae	.Lstore
	vmovsd	   (%rsi,%r9,8), %xmm2
	vmulsd	   (%rdx,%r9,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	incq	%r9
	jmp	.Lscalar_loop

.Lstore:
	vmovsd	%xmm0, (%rcx,%r8,8)		# y[i] = sum
	leaq	(%rsi,%rdi,8), %rsi		# advance L to the next row
	incq	%r8
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	ret

	.size	trmv, .-trmv
	.section	.note.GNU-stack,"",@progbits
