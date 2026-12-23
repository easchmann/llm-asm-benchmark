	.text
	.globl	mm3
	.type	mm3, @function

# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E
#   stack at entry: [rsp+8]=A [rsp+16]=B [rsp+24]=F [rsp+32]=C [rsp+40]=D [rsp+48]=G
#
# After "push rbp; mov rbp,rsp":
#   [rbp+16]=A [rbp+24]=B [rbp+32]=F [rbp+40]=C [rbp+48]=D [rbp+56]=G
# Locals: [rbp-48]=ni [rbp-56]=nj [rbp-64]=nk [rbp-72]=nl [rbp-80]=nm [rbp-88]=E
#
# Per-phase working registers:
#   rdi=nI  rsi=nK  rdx=nJ  rcx=nJ4=nJ&~4  rax=nJ8=nJ&~8
#   r8=8*nJ  r9=8*nK  r10=R base  r11=pR running
#   rbx=i  r12=j0  r13=k  r14=Lrow  r15=Orow
#
# Each phase: i-k-j loop nest, accumulate in ascending-k order, single store.

mm3:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$96, %rsp

	movq	%rdi, -48(%rbp)		# ni
	movq	%rsi, -56(%rbp)		# nj
	movq	%rdx, -64(%rbp)		# nk
	movq	%rcx, -72(%rbp)		# nl
	movq	%r8,  -80(%rbp)		# nm
	movq	%r9,  -88(%rbp)		# E

# =====================================================================
# Phase 1: E(i,j) = sum_k A(i,k) * B(k,j)        nI=ni, nK=nk, nJ=nj
# =====================================================================
	movq	-48(%rbp), %rdi		# nI = ni
	movq	-64(%rbp), %rsi		# nK = nk
	movq	-56(%rbp), %rdx		# nJ = nj
	movq	%rdx, %rax
	andq	$-8, %rax		# nJ8
	movq	%rdx, %rcx
	andq	$-4, %rcx		# nJ4
	leaq	(,%rdx,8), %r8		# strideJ8 = 8*nj
	leaq	(,%rsi,8), %r9		# strideK8 = 8*nk
	movq	16(%rbp), %r14		# Lrow = A
	movq	24(%rbp), %r10		# R = B
	movq	-88(%rbp), %r15		# Orow = E
	xorl	%ebx, %ebx		# i = 0
	jmp	.Lp1_i_test

.Lp1_i:
	xorl	%r12d, %r12d		# j0 = 0
	jmp	.Lp1_j8_test
.Lp1_j8:				# 8-wide main block
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	leaq	(%r10,%r12,8), %r11	# pR = B + 8*j0
	xorl	%r13d, %r13d		# k = 0
	jmp	.Lp1_k8_test
.Lp1_k8:
	vmovupd	(%r11), %ymm3
	vmovupd	32(%r11), %ymm4
	vbroadcastsd (%r14,%r13,8), %ymm2
	vmulpd	%ymm3, %ymm2, %ymm3
	vmulpd	%ymm4, %ymm2, %ymm4
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm1, %ymm1
	addq	%r8, %r11		# pR += 8*nj
	addq	$1, %r13
.Lp1_k8_test:
	cmpq	%rsi, %r13
	jl	.Lp1_k8
	vmovupd	%ymm0, (%r15,%r12,8)
	vmovupd	%ymm1, 32(%r15,%r12,8)
	addq	$8, %r12
.Lp1_j8_test:
	cmpq	%rax, %r12
	jl	.Lp1_j8

	jmp	.Lp1_j4_test
.Lp1_j4:				# one 4-wide remainder block
	vxorpd	%ymm0, %ymm0, %ymm0
	leaq	(%r10,%r12,8), %r11
	xorl	%r13d, %r13d
	jmp	.Lp1_k4_test
.Lp1_k4:
	vmovupd	(%r11), %ymm3
	vbroadcastsd (%r14,%r13,8), %ymm2
	vmulpd	%ymm3, %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	addq	%r8, %r11
	addq	$1, %r13
.Lp1_k4_test:
	cmpq	%rsi, %r13
	jl	.Lp1_k4
	vmovupd	%ymm0, (%r15,%r12,8)
	addq	$4, %r12
.Lp1_j4_test:
	cmpq	%rcx, %r12
	jl	.Lp1_j4

	jmp	.Lp1_ts_test
.Lp1_ts:				# scalar tail
	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%r10,%r12,8), %r11
	xorl	%r13d, %r13d
	jmp	.Lp1_ks_test
.Lp1_ks:
	vmovsd	(%r11), %xmm1
	vmovsd	(%r14,%r13,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	%r8, %r11
	addq	$1, %r13
.Lp1_ks_test:
	cmpq	%rsi, %r13
	jl	.Lp1_ks
	vmovsd	%xmm0, (%r15,%r12,8)
	addq	$1, %r12
.Lp1_ts_test:
	cmpq	%rdx, %r12
	jl	.Lp1_ts

	addq	%r9, %r14		# Lrow += 8*nk
	addq	%r8, %r15		# Orow += 8*nj
	addq	$1, %rbx
.Lp1_i_test:
	cmpq	%rdi, %rbx
	jl	.Lp1_i

# =====================================================================
# Phase 2: F(i,j) = sum_k C(i,k) * D(k,j)        nI=nj, nK=nm, nJ=nl
# =====================================================================
	movq	-56(%rbp), %rdi		# nI = nj
	movq	-80(%rbp), %rsi		# nK = nm
	movq	-72(%rbp), %rdx		# nJ = nl
	movq	%rdx, %rax
	andq	$-8, %rax		# nJ8
	movq	%rdx, %rcx
	andq	$-4, %rcx		# nJ4
	leaq	(,%rdx,8), %r8		# strideJ8 = 8*nl
	leaq	(,%rsi,8), %r9		# strideK8 = 8*nm
	movq	40(%rbp), %r14		# Lrow = C
	movq	48(%rbp), %r10		# R = D
	movq	32(%rbp), %r15		# Orow = F
	xorl	%ebx, %ebx		# i = 0
	jmp	.Lp2_i_test

.Lp2_i:
	xorl	%r12d, %r12d		# j0 = 0
	jmp	.Lp2_j8_test
.Lp2_j8:				# 8-wide main block
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	leaq	(%r10,%r12,8), %r11	# pR = D + 8*j0
	xorl	%r13d, %r13d		# k = 0
	jmp	.Lp2_k8_test
.Lp2_k8:
	vmovupd	(%r11), %ymm3
	vmovupd	32(%r11), %ymm4
	vbroadcastsd (%r14,%r13,8), %ymm2
	vmulpd	%ymm3, %ymm2, %ymm3
	vmulpd	%ymm4, %ymm2, %ymm4
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm1, %ymm1
	addq	%r8, %r11		# pR += 8*nl
	addq	$1, %r13
.Lp2_k8_test:
	cmpq	%rsi, %r13
	jl	.Lp2_k8
	vmovupd	%ymm0, (%r15,%r12,8)
	vmovupd	%ymm1, 32(%r15,%r12,8)
	addq	$8, %r12
.Lp2_j8_test:
	cmpq	%rax, %r12
	jl	.Lp2_j8

	jmp	.Lp2_j4_test
.Lp2_j4:				# one 4-wide remainder block
	vxorpd	%ymm0, %ymm0, %ymm0
	leaq	(%r10,%r12,8), %r11
	xorl	%r13d, %r13d
	jmp	.Lp2_k4_test
.Lp2_k4:
	vmovupd	(%r11), %ymm3
	vbroadcastsd (%r14,%r13,8), %ymm2
	vmulpd	%ymm3, %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	addq	%r8, %r11
	addq	$1, %r13
.Lp2_k4_test:
	cmpq	%rsi, %r13
	jl	.Lp2_k4
	vmovupd	%ymm0, (%r15,%r12,8)
	addq	$4, %r12
.Lp2_j4_test:
	cmpq	%rcx, %r12
	jl	.Lp2_j4

	jmp	.Lp2_ts_test
.Lp2_ts:				# scalar tail
	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%r10,%r12,8), %r11
	xorl	%r13d, %r13d
	jmp	.Lp2_ks_test
.Lp2_ks:
	vmovsd	(%r11), %xmm1
	vmovsd	(%r14,%r13,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	%r8, %r11
	addq	$1, %r13
.Lp2_ks_test:
	cmpq	%rsi, %r13
	jl	.Lp2_ks
	vmovsd	%xmm0, (%r15,%r12,8)
	addq	$1, %r12
.Lp2_ts_test:
	cmpq	%rdx, %r12
	jl	.Lp2_ts

	addq	%r9, %r14		# Lrow += 8*nm
	addq	%r8, %r15		# Orow += 8*nl
	addq	$1, %rbx
.Lp2_i_test:
	cmpq	%rdi, %rbx
	jl	.Lp2_i

# =====================================================================
# Phase 3: G(i,j) = sum_k E(i,k) * F(k,j)        nI=ni, nK=nj, nJ=nl
# =====================================================================
	movq	-48(%rbp), %rdi		# nI = ni
	movq	-56(%rbp), %rsi		# nK = nj
	movq	-72(%rbp), %rdx		# nJ = nl
	movq	%rdx, %rax
	andq	$-8, %rax		# nJ8
	movq	%rdx, %rcx
	andq	$-4, %rcx		# nJ4
	leaq	(,%rdx,8), %r8		# strideJ8 = 8*nl
	leaq	(,%rsi,8), %r9		# strideK8 = 8*nj
	movq	-88(%rbp), %r14		# Lrow = E
	movq	32(%rbp), %r10		# R = F
	movq	56(%rbp), %r15		# Orow = G
	xorl	%ebx, %ebx		# i = 0
	jmp	.Lp3_i_test

.Lp3_i:
	xorl	%r12d, %r12d		# j0 = 0
	jmp	.Lp3_j8_test
.Lp3_j8:				# 8-wide main block
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	leaq	(%r10,%r12,8), %r11	# pR = F + 8*j0
	xorl	%r13d, %r13d		# k = 0
	jmp	.Lp3_k8_test
.Lp3_k8:
	vmovupd	(%r11), %ymm3
	vmovupd	32(%r11), %ymm4
	vbroadcastsd (%r14,%r13,8), %ymm2
	vmulpd	%ymm3, %ymm2, %ymm3
	vmulpd	%ymm4, %ymm2, %ymm4
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm1, %ymm1
	addq	%r8, %r11		# pR += 8*nl
	addq	$1, %r13
.Lp3_k8_test:
	cmpq	%rsi, %r13
	jl	.Lp3_k8
	vmovupd	%ymm0, (%r15,%r12,8)
	vmovupd	%ymm1, 32(%r15,%r12,8)
	addq	$8, %r12
.Lp3_j8_test:
	cmpq	%rax, %r12
	jl	.Lp3_j8

	jmp	.Lp3_j4_test
.Lp3_j4:				# one 4-wide remainder block
	vxorpd	%ymm0, %ymm0, %ymm0
	leaq	(%r10,%r12,8), %r11
	xorl	%r13d, %r13d
	jmp	.Lp3_k4_test
.Lp3_k4:
	vmovupd	(%r11), %ymm3
	vbroadcastsd (%r14,%r13,8), %ymm2
	vmulpd	%ymm3, %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	addq	%r8, %r11
	addq	$1, %r13
.Lp3_k4_test:
	cmpq	%rsi, %r13
	jl	.Lp3_k4
	vmovupd	%ymm0, (%r15,%r12,8)
	addq	$4, %r12
.Lp3_j4_test:
	cmpq	%rcx, %r12
	jl	.Lp3_j4

	jmp	.Lp3_ts_test
.Lp3_ts:				# scalar tail
	vxorpd	%xmm0, %xmm0, %xmm0
	leaq	(%r10,%r12,8), %r11
	xorl	%r13d, %r13d
	jmp	.Lp3_ks_test
.Lp3_ks:
	vmovsd	(%r11), %xmm1
	vmovsd	(%r14,%r13,8), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	%r8, %r11
	addq	$1, %r13
.Lp3_ks_test:
	cmpq	%rsi, %r13
	jl	.Lp3_ks
	vmovsd	%xmm0, (%r15,%r12,8)
	addq	$1, %r12
.Lp3_ts_test:
	cmpq	%rdx, %r12
	jl	.Lp3_ts

	addq	%r9, %r14		# Lrow += 8*nj
	addq	%r8, %r15		# Orow += 8*nl
	addq	$1, %rbx
.Lp3_i_test:
	cmpq	%rdi, %rbx
	jl	.Lp3_i

	vzeroupper
	addq	$96, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	mm3, .-mm3
	.section .note.GNU-stack,"",@progbits
