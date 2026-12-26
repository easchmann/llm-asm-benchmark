	.text
	.globl	gesummv
	.type	gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# System V AMD64 argument locations:
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# Register allocation (caller-saved only, nothing saved/restored):
#   rax      = n4 = n & -4   (columns covered by the 256-bit loop)
#   r10      = i (row index)
#   r11      = j (column index)
#   rsi, rdx = running row pointers into A and B (+= 8*n per row)
#   ymm2     = vector accumulator for row i of A . x
#   ymm3     = vector accumulator for row i of B . x
#   ymm4     = loaded slice of x
#   ymm5/6   = loaded slices of A / B (also product temporaries)
#   xmm7/8   = reduction and final-combine scratch

gesummv:
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n4 = n rounded down to a multiple of 4
	xorl	%r10d, %r10d		# i = 0
	jmp	.Lrowcheck

.Lrow:
	vxorpd	%ymm2, %ymm2, %ymm2	# acc for A row dot product = 0
	vxorpd	%ymm3, %ymm3, %ymm3	# acc for B row dot product = 0
	xorl	%r11d, %r11d		# j = 0

	# vector loop: 4 columns per iteration, covers j = 0 .. n4-1
	cmpq	%rax, %r11
	jge	.Lvecdone
.Lvec:
	vmovupd	(%r8,%r11,8), %ymm4	# x[j..j+3]
	vmovupd	(%rsi,%r11,8), %ymm5	# A[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmovupd	(%rdx,%r11,8), %ymm6	# B[i][j..j+3]
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3
	addq	$4, %r11
	cmpq	%rax, %r11
	jl	.Lvec
.Lvecdone:

	# horizontal reduction of ymm2: scalar A dot product -> xmm2 lane 0
	vextractf128	$1, %ymm2, %xmm7
	vaddpd	%xmm7, %xmm2, %xmm2	# lanes 0+2, 1+3
	vunpckhpd	%xmm2, %xmm2, %xmm7
	vaddsd	%xmm7, %xmm2, %xmm2	# total in xmm2 lane 0

	# horizontal reduction of ymm3: scalar B dot product -> xmm3 lane 0
	vextractf128	$1, %ymm3, %xmm7
	vaddpd	%xmm7, %xmm3, %xmm3
	vunpckhpd	%xmm3, %xmm3, %xmm7
	vaddsd	%xmm7, %xmm3, %xmm3

	# scalar tail loop: j = n4 .. n-1 (0 to 3 iterations)
	cmpq	%rdi, %r11
	jge	.Ltaildone
.Ltail:
	vmovsd	(%r8,%r11,8), %xmm4	# x[j]
	vmovsd	(%rsi,%r11,8), %xmm5	# A[i][j]
	vmulsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm2, %xmm2
	vmovsd	(%rdx,%r11,8), %xmm6	# B[i][j]
	vmulsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm3, %xmm3
	addq	$1, %r11
	cmpq	%rdi, %r11
	jl	.Ltail
.Ltaildone:

	# tmp[i] = sumA ;  y[i] = alpha*tmp[i] + beta*sumB
	vmovsd	%xmm2, (%rcx,%r10,8)	# store tmp[i]
	vmulsd	%xmm2, %xmm0, %xmm7	# alpha * tmp[i]
	vmulsd	%xmm3, %xmm1, %xmm8	# beta  * sumB
	vaddsd	%xmm8, %xmm7, %xmm7
	vmovsd	%xmm7, (%r9,%r10,8)	# store y[i]

	# advance to next row
	leaq	(%rsi,%rdi,8), %rsi	# A row pointer += 8*n bytes
	leaq	(%rdx,%rdi,8), %rdx	# B row pointer += 8*n bytes
	addq	$1, %r10
.Lrowcheck:
	cmpq	%rdi, %r10
	jl	.Lrow

	vzeroupper
	ret
	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
