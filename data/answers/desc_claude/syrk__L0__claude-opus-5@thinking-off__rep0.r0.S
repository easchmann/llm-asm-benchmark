	.text
	.globl	syrk
	.type	syrk, @function

# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Computes, for i = 0..n-1:
#     C[i*n+j] *= beta                     (j = 0..i)
#     C[i*n+j] += (alpha*A[i*m+k])*A[j*m+k]   (k ascending, j = 0..i)
# in exactly that operation order (no FMA, no reassociation), vectorized
# over j (4 lanes) with on-the-fly 4x4 transposes of A.

syrk:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$72, %rsp

	testq	%rdi, %rdi
	jle	.Lepi

	movq	%rsi, 0(%rsp)			# m
	movq	%rdi, 8(%rsp)			# n
	movq	%rsi, %rax
	andq	$-4, %rax
	movq	%rax, 16(%rsp)			# m4 = m & ~3
	movq	%rcx, 24(%rsp)			# A base
	movq	%rdi, %rax
	shlq	$3, %rax
	movq	%rax, 32(%rsp)			# n*8

	movq	%rsi, %r11
	shlq	$3, %r11			# m*8
	leaq	(%r11,%r11,2), %rbx		# 3*m*8
	vbroadcastsd %xmm0, %ymm15		# alpha
	vbroadcastsd %xmm1, %ymm14		# beta
	movq	%rdx, %r13			# &C[i*n]
	movq	%rcx, %r14			# &A[i*m]
	xorq	%r10, %r10			# i = 0

#---------------------------------------------------------------- row loop
.Lrow:
	leaq	1(%r10), %r9			# cnt = i+1
	movq	24(%rsp), %rdi			# &A[jb*m], jb = 0
	xorq	%rbp, %rbp			# jb = 0
	movq	%r9, %r8
	andq	$-8, %r8			# n8 = cnt & ~7
	je	.Lrem

#------------------------------------------- 8 columns of C at a time
.Ljblk8:
	vmulpd	(%r13,%rbp,8), %ymm14, %ymm4	# c0 = beta*C[i,jb..jb+3]
	vmulpd	32(%r13,%rbp,8), %ymm14, %ymm13	# c1 = beta*C[i,jb+4..jb+7]
	movq	%rdi, %rsi			# rows jb..jb+3
	leaq	(%rdi,%r11,4), %rdx		# rows jb+4..jb+7
	xorq	%r15, %r15			# k = 0
	movq	16(%rsp), %rax			# m4
	testq	%rax, %rax
	je	.Lkt8
.Lkb8:
	vbroadcastsd (%r14,%r15,8), %ymm0
	vbroadcastsd 8(%r14,%r15,8), %ymm1
	vbroadcastsd 16(%r14,%r15,8), %ymm2
	vbroadcastsd 24(%r14,%r15,8), %ymm3
	vmulpd	%ymm15, %ymm0, %ymm0		# t_k = alpha*A[i*m+k]
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm3, %ymm3

	vmovupd	(%rsi), %ymm5
	vmovupd	(%rsi,%r11), %ymm6
	vmovupd	(%rsi,%r11,2), %ymm7
	vmovupd	(%rsi,%rbx), %ymm8
	vunpcklpd %ymm6, %ymm5, %ymm9
	vunpckhpd %ymm6, %ymm5, %ymm10
	vunpcklpd %ymm8, %ymm7, %ymm11
	vunpckhpd %ymm8, %ymm7, %ymm12
	vinsertf128 $1, %xmm11, %ymm9, %ymm5	# [a(j0,k0) a(j1,k0) a(j2,k0) a(j3,k0)]
	vinsertf128 $1, %xmm12, %ymm10, %ymm6	# k+1
	vperm2f128 $0x31, %ymm11, %ymm9, %ymm7	# k+2
	vperm2f128 $0x31, %ymm12, %ymm10, %ymm8	# k+3
	vmulpd	%ymm0, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmulpd	%ymm1, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4
	vmulpd	%ymm2, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm4, %ymm4
	vmulpd	%ymm3, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm4, %ymm4

	vmovupd	(%rdx), %ymm5
	vmovupd	(%rdx,%r11), %ymm6
	vmovupd	(%rdx,%r11,2), %ymm7
	vmovupd	(%rdx,%rbx), %ymm8
	vunpcklpd %ymm6, %ymm5, %ymm9
	vunpckhpd %ymm6, %ymm5, %ymm10
	vunpcklpd %ymm8, %ymm7, %ymm11
	vunpckhpd %ymm8, %ymm7, %ymm12
	vinsertf128 $1, %xmm11, %ymm9, %ymm5
	vinsertf128 $1, %xmm12, %ymm10, %ymm6
	vperm2f128 $0x31, %ymm11, %ymm9, %ymm7
	vperm2f128 $0x31, %ymm12, %ymm10, %ymm8
	vmulpd	%ymm0, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm13, %ymm13
	vmulpd	%ymm1, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm13, %ymm13
	vmulpd	%ymm2, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm13, %ymm13
	vmulpd	%ymm3, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm13, %ymm13

	addq	$32, %rsi
	addq	$32, %rdx
	addq	$4, %r15
	cmpq	%rax, %r15
	jb	.Lkb8
.Lkt8:						# leftover k (m & 3)
	cmpq	0(%rsp), %r15
	jae	.Lkt8e
	vbroadcastsd (%r14,%r15,8), %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovsd	(%rsi), %xmm5
	vmovhpd	(%rsi,%r11), %xmm5, %xmm5
	vmovsd	(%rsi,%r11,2), %xmm6
	vmovhpd	(%rsi,%rbx), %xmm6, %xmm6
	vinsertf128 $1, %xmm6, %ymm5, %ymm5
	vmulpd	%ymm0, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmovsd	(%rdx), %xmm7
	vmovhpd	(%rdx,%r11), %xmm7, %xmm7
	vmovsd	(%rdx,%r11,2), %xmm8
	vmovhpd	(%rdx,%rbx), %xmm8, %xmm8
	vinsertf128 $1, %xmm8, %ymm7, %ymm7
	vmulpd	%ymm0, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm13, %ymm13
	addq	$8, %rsi
	addq	$8, %rdx
	incq	%r15
	jmp	.Lkt8
.Lkt8e:
	vmovupd	%ymm4, (%r13,%rbp,8)
	vmovupd	%ymm13, 32(%r13,%rbp,8)
	addq	$8, %rbp
	leaq	(%rdi,%r11,8), %rdi
	cmpq	%r8, %rbp
	jb	.Ljblk8

#------------------------------------------- remaining 1..7 columns, masked
.Lrem:
.Lreml:
	movq	%r9, %rcx
	subq	%rbp, %rcx			# rem = cnt - jb
	jle	.Lnxt
	cmpq	$4, %rcx
	jbe	.Lrem1
	movl	$4, %ecx			# lanes = min(rem,4)
.Lrem1:
	movl	$4, %r8d
	subq	%rcx, %r8			# 4 - lanes
	leaq	.Lmtab(%rip), %rcx
	vmovupd	(%rcx,%r8,8), %ymm13		# lane mask
	# row pointers, clamped to row n-1 so no out-of-range A access
	movq	8(%rsp), %r8
	decq	%r8
	subq	%rbp, %r8			# d = n-1-jb  (>= 0)
	movq	%rdi, %rsi
	movq	%rdi, %rdx
	movq	%rdi, %rcx
	cmpq	$1, %r8
	jl	.Lrem2
	addq	%r11, %rsi
	addq	%r11, %rdx
	addq	%r11, %rcx
	cmpq	$2, %r8
	jl	.Lrem2
	addq	%r11, %rdx
	addq	%r11, %rcx
	cmpq	$3, %r8
	jl	.Lrem2
	addq	%r11, %rcx
.Lrem2:
	leaq	(%r13,%rbp,8), %r8
	vmaskmovpd (%r8), %ymm13, %ymm4
	vmulpd	%ymm14, %ymm4, %ymm4		# c = beta*C
	movq	%rdi, %r12
	xorq	%r15, %r15
	movq	16(%rsp), %rax			# m4
	testq	%rax, %rax
	je	.Lmkt
.Lmkb:
	vbroadcastsd (%r14,%r15,8), %ymm0
	vbroadcastsd 8(%r14,%r15,8), %ymm1
	vbroadcastsd 16(%r14,%r15,8), %ymm2
	vbroadcastsd 24(%r14,%r15,8), %ymm3
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm3, %ymm3
	vmovupd	(%r12), %ymm5
	vmovupd	(%rsi), %ymm6
	vmovupd	(%rdx), %ymm7
	vmovupd	(%rcx), %ymm8
	vunpcklpd %ymm6, %ymm5, %ymm9
	vunpckhpd %ymm6, %ymm5, %ymm10
	vunpcklpd %ymm8, %ymm7, %ymm11
	vunpckhpd %ymm8, %ymm7, %ymm12
	vinsertf128 $1, %xmm11, %ymm9, %ymm5
	vinsertf128 $1, %xmm12, %ymm10, %ymm6
	vperm2f128 $0x31, %ymm11, %ymm9, %ymm7
	vperm2f128 $0x31, %ymm12, %ymm10, %ymm8
	vmulpd	%ymm0, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmulpd	%ymm1, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4
	vmulpd	%ymm2, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm4, %ymm4
	vmulpd	%ymm3, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm4, %ymm4
	addq	$32, %r12
	addq	$32, %rsi
	addq	$32, %rdx
	addq	$32, %rcx
	addq	$4, %r15
	cmpq	%rax, %r15
	jb	.Lmkb
.Lmkt:
	cmpq	0(%rsp), %r15
	jae	.Lmkte
	vbroadcastsd (%r14,%r15,8), %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovsd	(%r12), %xmm5
	vmovhpd	(%rsi), %xmm5, %xmm5
	vmovsd	(%rdx), %xmm6
	vmovhpd	(%rcx), %xmm6, %xmm6
	vinsertf128 $1, %xmm6, %ymm5, %ymm5
	vmulpd	%ymm0, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	addq	$8, %r12
	addq	$8, %rsi
	addq	$8, %rdx
	addq	$8, %rcx
	incq	%r15
	jmp	.Lmkt
.Lmkte:
	leaq	(%r13,%rbp,8), %r8
	vmaskmovpd %ymm4, %ymm13, (%r8)
	addq	$4, %rbp
	leaq	(%rdi,%r11,4), %rdi
	jmp	.Lreml

.Lnxt:
	incq	%r10
	addq	32(%rsp), %r13
	addq	%r11, %r14
	cmpq	8(%rsp), %r10
	jb	.Lrow

.Lepi:
	addq	$72, %rsp
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	syrk, .-syrk

	.section .rodata
	.align	32
.Lmtab:
	.quad	-1, -1, -1, -1, 0, 0, 0, 0
