# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# Computes: x1[i] += sum_j A[i][j]*y_1[j]
#           x2[j] += A[i][j]*y_2[i]  for all i,j
#
# System V AMD64: n=rdi, x1=rsi, x2=rdx, y_1=rcx, y_2=r8, A=r9
#
# Register usage:
#   r9  : pointer to current row of A (advanced by 8*n per row)
#   r10 : row index i
#   r11 : column index j
#   rax : n & ~3  (bound of vector loop)
#   ymm2 : dot-product accumulator for x1 (row i)
#   ymm3 : y_2[i] broadcast
#   ymm0/ymm1/ymm4/ymm5 : temporaries
#   xmm1 : scalar tail accumulator

	.text
	.globl	mvt
	.type	mvt, @function
mvt:
	# rax = n & ~3 : number of columns processed vectorized
	mov	%rdi, %rax
	and	$-4, %rax
	xor	%r10d, %r10d		# i = 0

.Lrow_loop:
	cmp	%rdi, %r10		# i < n ?
	jge	.Ldone

	vxorpd	%ymm2, %ymm2, %ymm2	# reset dot-product accumulator
	vbroadcastsd	(%r8,%r10,8), %ymm3  # ymm3 = y_2[i] broadcast

	xor	%r11d, %r11d		# j = 0
	jmp	.Lvec_check

.Lvec_body:
	vmovupd	(%r9,%r11,8), %ymm0	# A[i][j..j+3]
	vmulpd	(%rcx,%r11,8), %ymm0, %ymm4   # A * y_1[j..j+3]
	vaddpd	%ymm4, %ymm2, %ymm2
	vmulpd	%ymm3, %ymm0, %ymm5           # A * y_2[i]
	vmovupd	(%rdx,%r11,8), %ymm1          # x2[j..j+3]
	vaddpd	%ymm5, %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%r11,8)
	add	$4, %r11

.Lvec_check:
	cmp	%rax, %r11
	jl	.Lvec_body

	# scalar tail: j from rax to n-1
	vxorpd	%xmm1, %xmm1, %xmm1	# scalar accumulator
	jmp	.Ltail_check

.Ltail_body:
	vmovsd	(%r9,%r11,8), %xmm0     # A[i][j]
	vmulsd	(%rcx,%r11,8), %xmm0, %xmm4   # A[i][j] * y_1[j]
	vaddsd	%xmm4, %xmm1, %xmm1
	vmulsd	(%r8,%r10,8), %xmm0, %xmm5    # A[i][j] * y_2[i]
	vaddsd	(%rdx,%r11,8), %xmm5, %xmm5   # x2[j] + ...
	vmovsd	%xmm5, (%rdx,%r11,8)
	inc	%r11

.Ltail_check:
	cmp	%rdi, %r11
	jl	.Ltail_body

	# reduce ymm2 (4 horizontal sums, two passes) + tail, add to x1[i]
	vhaddpd	%ymm2, %ymm2, %ymm2
	vhaddpd	%ymm2, %ymm2, %ymm2
	vextractf128	$1, %ymm2, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0     # full row sum
	vaddsd	%xmm1, %xmm0, %xmm0     # plus scalar tail sum
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0   # x1[i] + sum
	vmovsd	%xmm0, (%rsi,%r10,8)

	# advance to next row of A: pointer += 8*n
	lea	(%r9,%rdi,8), %r9
	inc	%r10
	jmp	.Lrow_loop

.Ldone:
	vzeroupper
	ret
	.size	mvt, .-mvt
