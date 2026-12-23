	.text
	.globl syrk
	.type syrk, @function

syrk:
	# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
	# rdi=n, rsi=m, rdx=C, rcx=A, xmm0=alpha, xmm1=beta

	# Save callee-saved register rbx
	pushq	%rbx

	# m in rsi. Compute rbx = m & ~3 (largest multiple of 4 <= m)
	movq	%rsi, %rbx
	andl	$-4, %ebx

	# r9 = C (current row of C)
	movq	%rdx, %r9

	# r8 = A (current row i of A)
	movq	%rcx, %r8

	# rdx will be used as row index i
	movq	$0, %rdx

	# r11 = j (inner loop index)
	# rax = k (innermost index)

	# Loop over rows i
.Lrow_loop:
	cmpq	%rdi, %rdx
	jge	.Ldone

	# r9 = C + i*n*8 (already advanced)
	# r8 = A + i*m*8 (already advanced)

	# Reset j to 0, r10 = A (row 0 of A)
	movq	$0, %r11
	movq	%rcx, %r10

	# rsi is m, but we've moved m to rbx for vector part. Keep rsi = m.
	# Actually rsi is still m (input), good.

.Lcol_loop:
	# j in r11, compare with i (rdx)
	cmpq	%rdx, %r11
	jg	.Lnext_row

	# Compute dot = sum_k A[i][k] * A[j][k]
	# r8 = &A[i][0], r10 = &A[j][0]

	# Clear accumulator ymm2
	vxorps	%ymm2, %ymm2, %ymm2

	# k = 0
	movq	$0, %rax

	# Vector part: k < (m & ~3)
.Lvec_loop:
	cmpq	%rbx, %rax
	jge	.Lscalar_part

	# Load 4 doubles from row i and row j
	vmovupd	(%r8, %rax, 8), %ymm3
	vmovupd	(%r10, %rax, 8), %ymm4
	vmulpd	%ymm3, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	addq	$4, %rax
	jmp	.Lvec_loop

.Lscalar_part:
	# Scalar tail: k < m
.Lscalar_tail:
	cmpq	%rsi, %rax
	jge	.Lreduce

	# Load one double from each
	vmovsd	(%r8, %rax, 8), %xmm4
	vmovsd	(%r10, %rax, 8), %xmm5
	vmulpd	%xmm4, %xmm5, %xmm5
	vaddpd	%xmm5, %xmm2, %ymm2

	addq	$1, %rax
	jmp	.Lscalar_tail

.Lreduce:
	# Reduce ymm2 to scalar
	# ymm2 = [x0, x1, x2, x3]
	# Add lower and upper halves: xmm4 = x0+x2, xmm5 = x1+x3
	# Actually: vextractf128 $1, %ymm2 -> xmm5 (upper half: x2, x3)
	# vxorps lower with itself? No:
	# Let's do:
	#   vextractf128 $1, %ymm2, %xmm5
	#   vaddsd %xmm5, %xmm2 -> no, need to be careful.
	# Standard 256-bit horizontal sum for 4 doubles:
	#   xmm4 = lower half of ymm2 = [x0, x1]
	#   xmm5 = upper half of ymm2 = [x2, x3]
	#   xmm4 += xmm5  -> [x0+x2, x1+x3]
	#   then xmm4 += shift(xmm4) -> [x0+x2+x1+x3, ...]
	#   take low element.

	vextractf128	$1, %ymm2, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2
	# Now xmm2 = [x0+x2, x1+x3]
	# Shift right by 8 bytes: use vextractf128 or vpermilpd
	# vpermilpd $0x55, %xmm2, %xmm3 -> [x1+x3, x0+x2]
	vpermilpd	$0x55, %xmm2, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	# xmm2 low element = sum

	# C[i][j] = beta * C[i][j] + alpha * d
	# C[i][j] is at r9 + 8*j = r9 + r11*8
	vmovsd	(%r9, %r11, 8), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4     # beta * C
	vmulsd	%xmm0, %xmm2, %xmm5     # alpha * d
	vaddsd	%xmm5, %xmm4, %xmm4     # sum
	vmovsd	%xmm4, (%r9, %r11, 8)

	# Advance j: r11++, r10 += 8*m
	addq	$1, %r11
	leaq	(%r10, %rsi, 8), %r10

	jmp	.Lcol_loop

.Lnext_row:
	# Advance to next row
	# r9 += 8*n
	leaq	(%r9, %rdi, 8), %r9
	# r8 += 8*m
	leaq	(%r8, %rsi, 8), %r8
	# i++
	addq	$1, %rdx

	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	popq	%rbx
	ret
	.size syrk, .-syrk
