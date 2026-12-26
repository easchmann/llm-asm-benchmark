	.text
	.globl	syrk
	.type	syrk, @function
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# register map:
#   rdi n      rsi m      rcx A base   r8  i        r9  &C[i*n]
#   r10 &A[i*m]           r11 j0       rbx &A[j0*m] r12 m*8
#   r13 k      r14 3*m*8  r15/rax row ptrs          rbp m & ~3
#   ymm15 = alpha (bcast), ymm14 = beta (bcast)
syrk:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	vbroadcastsd	%xmm0, %ymm15		# alpha
	vbroadcastsd	%xmm1, %ymm14		# beta

	movq	%rsi, %r12
	shlq	$3, %r12			# m*8
	leaq	(%r12,%r12,2), %r14		# 3*m*8
	movq	%rsi, %rbp
	andq	$-4, %rbp			# m4 = m & ~3

	movq	%rdx, %r9			# &C[0]
	movq	%rcx, %r10			# &A[0]
	xorl	%r8d, %r8d			# i = 0

# ---------------------------------------------------------------- i loop
.Li_loop:
	xorl	%r11d, %r11d			# j0 = 0
	movq	%rcx, %rbx			# &A[j0*m]

# ------------------------------------------- blocks of 8 columns j
.Lj_block:
	leaq	7(%r11), %rax
	cmpq	%r8, %rax
	jg	.Lj_tail			# j0+7 > i  -> scalar tail

	# c0 = beta * C[i*n + j0 .. j0+3],  c1 = beta * C[.. j0+4 .. j0+7]
	vmulpd	(%r9,%r11,8), %ymm14, %ymm0
	vmulpd	32(%r9,%r11,8), %ymm14, %ymm1

	xorl	%r13d, %r13d			# k = 0
	movq	%rbx, %rax			# &A[j0*m + k]
	leaq	(%rbx,%r12,4), %r15		# &A[(j0+4)*m + k]
	testq	%rbp, %rbp
	jz	.Lk4_done

# k processed 4 at a time, j in 8 lanes
.Lk4_loop:
	# ---- rows j0 .. j0+3, columns k..k+3
	vmovupd	(%rax), %ymm2
	vmovupd	(%rax,%r12,1), %ymm3
	vmovupd	(%rax,%r12,2), %ymm4
	vmovupd	(%rax,%r14,1), %ymm5
	vunpcklpd %ymm3, %ymm2, %ymm10
	vunpckhpd %ymm3, %ymm2, %ymm11
	vunpcklpd %ymm5, %ymm4, %ymm12
	vunpckhpd %ymm5, %ymm4, %ymm13
	vperm2f128 $0x20, %ymm12, %ymm10, %ymm2	# col k+0
	vperm2f128 $0x20, %ymm13, %ymm11, %ymm3	# col k+1
	vperm2f128 $0x31, %ymm12, %ymm10, %ymm4	# col k+2
	vperm2f128 $0x31, %ymm13, %ymm11, %ymm5	# col k+3

	# ---- rows j0+4 .. j0+7, columns k..k+3
	vmovupd	(%r15), %ymm6
	vmovupd	(%r15,%r12,1), %ymm7
	vmovupd	(%r15,%r12,2), %ymm8
	vmovupd	(%r15,%r14,1), %ymm9
	vunpcklpd %ymm7, %ymm6, %ymm10
	vunpckhpd %ymm7, %ymm6, %ymm11
	vunpcklpd %ymm9, %ymm8, %ymm12
	vunpckhpd %ymm9, %ymm8, %ymm13
	vperm2f128 $0x20, %ymm12, %ymm10, %ymm6	# col k+0
	vperm2f128 $0x20, %ymm13, %ymm11, %ymm7	# col k+1
	vperm2f128 $0x31, %ymm12, %ymm10, %ymm8	# col k+2
	vperm2f128 $0x31, %ymm13, %ymm11, %ymm9	# col k+3

	# ---- k + 0
	vbroadcastsd (%r10,%r13,8), %ymm10
	vmulpd	%ymm15, %ymm10, %ymm10		# t = alpha*A[i*m+k]
	vmulpd	%ymm2, %ymm10, %ymm11
	vmulpd	%ymm6, %ymm10, %ymm12
	vaddpd	%ymm11, %ymm0, %ymm0
	vaddpd	%ymm12, %ymm1, %ymm1
	# ---- k + 1
	vbroadcastsd 8(%r10,%r13,8), %ymm10
	vmulpd	%ymm15, %ymm10, %ymm10
	vmulpd	%ymm3, %ymm10, %ymm11
	vmulpd	%ymm7, %ymm10, %ymm12
	vaddpd	%ymm11, %ymm0, %ymm0
	vaddpd	%ymm12, %ymm1, %ymm1
	# ---- k + 2
	vbroadcastsd 16(%r10,%r13,8), %ymm10
	vmulpd	%ymm15, %ymm10, %ymm10
	vmulpd	%ymm4, %ymm10, %ymm11
	vmulpd	%ymm8, %ymm10, %ymm12
	vaddpd	%ymm11, %ymm0, %ymm0
	vaddpd	%ymm12, %ymm1, %ymm1
	# ---- k + 3
	vbroadcastsd 24(%r10,%r13,8), %ymm10
	vmulpd	%ymm15, %ymm10, %ymm10
	vmulpd	%ymm5, %ymm10, %ymm11
	vmulpd	%ymm9, %ymm10, %ymm12
	vaddpd	%ymm11, %ymm0, %ymm0
	vaddpd	%ymm12, %ymm1, %ymm1

	addq	$32, %rax
	addq	$32, %r15
	addq	$4, %r13
	cmpq	%rbp, %r13
	jb	.Lk4_loop

.Lk4_done:
	vmovupd	%ymm0, (%r9,%r11,8)
	vmovupd	%ymm1, 32(%r9,%r11,8)

	cmpq	%rsi, %rbp
	je	.Lblk_next			# no k remainder

	# ---- k remainder (m-m4 < 4 values), scalar over the 8 columns
	xorl	%edx, %edx			# jj = 0
	leaq	(%r9,%r11,8), %r15		# &C[i*n + j0]
	movq	%rbx, %rax			# &A[(j0+jj)*m]
.Lkt_j:
	vmovsd	(%r15,%rdx,8), %xmm2
	movq	%rbp, %r13			# k = m4
.Lkt_k:
	vmovsd	(%r10,%r13,8), %xmm3
	vmulsd	%xmm15, %xmm3, %xmm3		# alpha*A[i*m+k]
	vmulsd	(%rax,%r13,8), %xmm3, %xmm3	# * A[j*m+k]
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%r13
	cmpq	%rsi, %r13
	jb	.Lkt_k
	vmovsd	%xmm2, (%r15,%rdx,8)
	addq	%r12, %rax
	incq	%rdx
	cmpq	$8, %rdx
	jb	.Lkt_j

.Lblk_next:
	addq	$8, %r11
	leaq	(%rbx,%r12,8), %rbx		# &A[(j0+8)*m]
	jmp	.Lj_block

# ------------------------------------------- remaining columns (< 8), scalar
.Lj_tail:
	cmpq	%r8, %r11
	jg	.Li_next
.Ljt_loop:
	vmulsd	(%r9,%r11,8), %xmm14, %xmm2	# s = beta * C[i*n+j]
	xorl	%r13d, %r13d			# k = 0
.Ljt_k:
	vmovsd	(%r10,%r13,8), %xmm3
	vmulsd	%xmm15, %xmm3, %xmm3		# alpha*A[i*m+k]
	vmulsd	(%rbx,%r13,8), %xmm3, %xmm3	# * A[j*m+k]
	vaddsd	%xmm3, %xmm2, %xmm2
	incq	%r13
	cmpq	%rsi, %r13
	jb	.Ljt_k
	vmovsd	%xmm2, (%r9,%r11,8)
	addq	%r12, %rbx
	incq	%r11
	cmpq	%r8, %r11
	jle	.Ljt_loop

.Li_next:
	addq	%r12, %r10			# &A[(i+1)*m]
	leaq	(%r9,%rdi,8), %r9		# &C[(i+1)*n]
	incq	%r8
	cmpq	%rdi, %r8
	jb	.Li_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
