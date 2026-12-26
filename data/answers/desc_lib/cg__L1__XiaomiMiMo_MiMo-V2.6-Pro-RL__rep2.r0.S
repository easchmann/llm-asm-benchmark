#
#  double cg(long nx, long ny, long nz, long iters,
#            const double *b, double *x, double *work)
#
#  System V AMD64 ABI, GNU as, AT&T syntax
#
#  r = work, p = work + N, q = work + 2N   (N = nx*ny*nz)
#

# --------------------------------------------------------------- rodata
	.section	.rodata
	.align	8
.LCTAB:	# 6 + m , m = 0..4  (number of missing in-plane neighbours)
	.double	6.0
	.double	7.0
	.double	8.0
	.double	9.0
	.double	10.0

	.text

# ---------------------------------------------------------------
# macro STENCIL :  out = A(u)
#   in : %r8 = u base , %r9 = out base
#   out[k] = 6*u[k] - sum of the existing neighbours
#   Missing neighbours are replaced by *self* and the coefficient is
#   increased by the number of missing ones, so terms simply cancel.
#  (uses rax,rbx,rcx,rdx,rdi,r10-r15, xmm/ymm)
# ---------------------------------------------------------------
	.macro	STENCIL
	movq	-144(%rbp), %rbx		# 8*nz      (j step, bytes)
	movq	-152(%rbp), %rcx		# 8*ny*nz   (i step, bytes)
	movq	-64(%rbp), %rdx			# nz
	movq	$0, -200(%rbp)			# ix
.LSi\@:
	movq	$0, -208(%rbp)			# jy
.LSj\@:
	# --- m = #missing i/j neighbours, c = 6+m ---
	xorl	%eax, %eax
	movq	-200(%rbp), %rdi
	testq	%rdi, %rdi
	sete	%al				# i-1 missing
	cmpq	-160(%rbp), %rdi
	sete	%r14b				# i+1 missing
	addb	%r14b, %al
	movq	-208(%rbp), %rdi
	testq	%rdi, %rdi
	sete	%r14b				# j-1 missing
	addb	%r14b, %al
	cmpq	-168(%rbp), %rdi
	sete	%r14b				# j+1 missing
	addb	%r14b, %al
	lea	.LCTAB(%rip), %rdi
	movzbl	%al, %eax
	vbroadcastsd	(%rdi,%rax,8), %ymm0	# c in all lanes

	# --- neighbour row pointers (missing ones -> self) ---
	movq	%r8, %r10			# jlo
	cmpq	$0, -208(%rbp)
	je	.LSs1\@
	subq	%rbx, %r10
.LSs1\@:
	leaq	(%r8,%rbx), %r11		# jhi
	movq	-208(%rbp), %rdi
	cmpq	-168(%rbp), %rdi
	jne	.LSs2\@
	movq	%r8, %r11
.LSs2\@:
	movq	%r8, %r12			# ilo
	cmpq	$0, -200(%rbp)
	je	.LSs3\@
	subq	%rcx, %r12
.LSs3\@:
	leaq	(%r8,%rcx), %r13		# ihi
	movq	-200(%rbp), %rdi
	cmpq	-160(%rbp), %rdi
	jne	.LSs4\@
	movq	%r8, %r13
.LSs4\@:

	# --- k = 0 : "k-1" neighbour simply omitted ---
	vmovsd	(%r8), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm2		# c*u[0]
	vsubsd	(%r10), %xmm2, %xmm2
	vsubsd	(%r11), %xmm2, %xmm2
	vsubsd	(%r12), %xmm2, %xmm2
	vsubsd	(%r13), %xmm2, %xmm2
	cmpq	$1, %rdx
	je	.LSk0\@				# nz == 1 : no k+1 either
	vsubsd	8(%r8), %xmm2, %xmm2
.LSk0\@:
	vmovsd	%xmm2, (%r9)
	cmpq	$1, %rdx
	je	.LSrow\@			# row finished

	# --- k = nz-1 : "k+1" neighbour simply omitted ---
	movq	%rbx, %rdi
	subq	$8, %rdi			# offset of last element
	vmovsd	(%r8,%rdi), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm2
	vsubsd	(%r10,%rdi), %xmm2, %xmm2
	vsubsd	(%r11,%rdi), %xmm2, %xmm2
	vsubsd	(%r12,%rdi), %xmm2, %xmm2
	vsubsd	(%r13,%rdi), %xmm2, %xmm2
	vsubsd	-8(%r8,%rdi), %xmm2, %xmm2	# k-1
	vmovsd	%xmm2, (%r9,%rdi)

	# --- interior k = 1 .. nz-2 (full 7 point stencil) ---
	movq	%rdx, %rax
	subq	$2, %rax			# count = nz-2
	jle	.LSrow\@
	movq	%rax, %r15			# tail count
	andq	$-4, %rax			# elements handled by AVX
	subq	%rax, %r15			# leftover
	movq	$8, %rdi			# offset (k = 1)
	testq	%rax, %rax
	jz	.LStsc\@
	movq	%rax, %r14
.LSvec\@:
	vmovupd	(%r8,%rdi), %ymm1		# u[k..k+3]
	vmovupd	-8(%r8,%rdi), %ymm2		# u[k-1..k+2]
	vmovupd	8(%r8,%rdi), %ymm3		# u[k+1..k+4]
	vaddpd	%ymm3, %ymm2, %ymm4		# k- + k+
	vmovupd	(%r10,%rdi), %ymm5
	vaddpd	(%r11,%rdi), %ymm5, %ymm5
	vaddpd	(%r12,%rdi), %ymm5, %ymm5
	vaddpd	(%r13,%rdi), %ymm5, %ymm5	# i/j neighbours
	vaddpd	%ymm5, %ymm4, %ymm4
	vmulpd	%ymm0, %ymm1, %ymm1
	vsubpd	%ymm4, %ymm1, %ymm1
	vmovupd	%ymm1, (%r9,%rdi)
	addq	$32, %rdi
	subq	$4, %r14
	jnz	.LSvec\@
	testq	%r15, %r15
	jz	.LSrow\@
.LStsc\@:
	vmovsd	(%r8,%rdi), %xmm1
	vmulsd	%xmm1, %xmm0, %xmm2
	vsubsd	-8(%r8,%rdi), %xmm2, %xmm2
	vsubsd	8(%r8,%rdi), %xmm2, %xmm2
	vsubsd	(%r10,%rdi), %xmm2, %xmm2
	vsubsd	(%r11,%rdi), %xmm2, %xmm2
	vsubsd	(%r12,%rdi), %xmm2, %xmm2
	vsubsd	(%r13,%rdi), %xmm2, %xmm2
	vmovsd	%xmm2, (%r9,%rdi)
	addq	$8, %rdi
	decq	%r15
	jnz	.LStsc\@

.LSrow\@:
	addq	%rbx, %r8			# next row of u
	addq	%rbx, %r9			# next row of out
	incq	-208(%rbp)
	movq	-208(%rbp), %rax
	cmpq	-56(%rbp), %rax			# jy < ny ?
	jl	.LSj\@
	movq	$0, -208(%rbp)
	incq	-200(%rbp)
	movq	-200(%rbp), %rax
	cmpq	-48(%rbp), %rax			# ix < nx ?
	jl	.LSi\@
	.endm

# ---------------------------------------------------------------
	.globl	cg
	.type	cg, @function
cg:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$216, %rsp

	movq	%rdi, -48(%rbp)			# nx
	movq	%rsi, -56(%rbp)			# ny
	movq	%rdx, -64(%rbp)			# nz
	movq	%rcx, -72(%rbp)			# iters
	movq	%r8,  -80(%rbp)			# b
	movq	%r9,  -88(%rbp)			# x
	movq	16(%rbp), %rax
	movq	%rax, -96(%rbp)			# work

	# N = nx*ny*nz
	movq	%rdi, %rax
	imulq	%rsi, %rax
	imulq	%rdx, %rax
	movq	%rax, -104(%rbp)		# N

	# work layout: r | p | q
	leaq	0(,%rax,8), %rcx
	movq	-96(%rbp), %rdx
	movq	%rdx, -112(%rbp)		# r
	addq	%rcx, %rdx
	movq	%rdx, -120(%rbp)		# p
	addq	%rcx, %rdx
	movq	%rdx, -128(%rbp)		# q

	# step sizes and row limits
	movq	-56(%rbp), %rax
	imulq	-64(%rbp), %rax
	leaq	0(,%rax,8), %rdx
	movq	%rdx, -152(%rbp)		# 8*ny*nz
	movq	-64(%rbp), %rax
	leaq	0(,%rax,8), %rdx
	movq	%rdx, -144(%rbp)		# 8*nz
	movq	-48(%rbp), %rax
	decq	%rax
	movq	%rax, -160(%rbp)		# nx-1
	movq	-56(%rbp), %rax
	decq	%rax
	movq	%rax, -168(%rbp)		# ny-1

	# ---------------- q = A(x) ----------------
	movq	-88(%rbp), %r8			# u   = x
	movq	-128(%rbp), %r9			# out = q
	STENCIL

	# ---------------- r = b - q , p = r , rr = r.r ----------------
	movq	-80(%rbp), %r8			# b
	movq	-128(%rbp), %r9			# q
	movq	-112(%rbp), %r10		# r
	movq	-120(%rbp), %r11		# p
	movq	-104(%rbp), %rdx		# N
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm4, %ymm4, %ymm4
	movq	%rdx, %rax
	andq	$-8, %rax
	xorq	%rdi, %rdi
	testq	%rax, %rax
	jz	.LInitTail
	movq	%rax, %r14
.LInit8:
	vmovupd	(%r8,%rdi), %ymm2
	vsubpd	(%r9,%rdi), %ymm2, %ymm2	# b - A(x)
	vmovupd	%ymm2, (%r10,%rdi)
	vmovupd	%ymm2, (%r11,%rdi)
	vmulpd	%ymm2, %ymm2, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	vmovupd	32(%r8,%rdi), %ymm2
	vsubpd	32(%r9,%rdi), %ymm2, %ymm2
	vmovupd	%ymm2, 32(%r10,%rdi)
	vmovupd	%ymm2, 32(%r11,%rdi)
	vmulpd	%ymm2, %ymm2, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$64, %rdi
	subq	$8, %r14
	jnz	.LInit8
.LInitTail:
	movq	%rdx, %r15
	subq	%rax, %r15
	testq	%r15, %r15
	jz	.LInitRed
.LInitT:
	vmovsd	(%r8,%rdi), %xmm2
	vsubsd	(%r9,%rdi), %xmm2, %xmm2
	vmovsd	%xmm2, (%r10,%rdi)
	vmovsd	%xmm2, (%r11,%rdi)
	vmulsd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4
	addq	$8, %rdi
	decq	%r15
	jnz	.LInitT
.LInitRed:
	vaddpd	%ymm1, %ymm0, %ymm2
	vextractf128	$1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm4, %xmm2, %xmm0
	vmovsd	%xmm0, -136(%rbp)		# rr

# ---------------------------------------------------------------
.Liters:
	movq	-72(%rbp), %rax
	testq	%rax, %rax
	jle	.Ldone
	decq	%rax
	movq	%rax, -72(%rbp)

	# ---------------- q = A(p) ----------------
	movq	-120(%rbp), %r8			# u   = p
	movq	-128(%rbp), %r9			# out = q
	STENCIL

	# ---------------- p.q ----------------
	movq	-120(%rbp), %r8
	movq	-128(%rbp), %r9
	movq	-104(%rbp), %rdx
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm4, %ymm4, %ymm4
	movq	%rdx, %rax
	andq	$-8, %rax
	xorq	%rdi, %rdi
	testq	%rax, %rax
	jz	.LDotTail
	movq	%rax, %r14
.LDot8:
	vmovupd	(%r8,%rdi), %ymm2
	vmovupd	(%r9,%rdi), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	32(%r8,%rdi), %ymm2
	vmovupd	32(%r9,%rdi), %ymm3
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	addq	$64, %rdi
	subq	$8, %r14
	jnz	.LDot8
.LDotTail:
	movq	%rdx, %r15
	subq	%rax, %r15
	testq	%r15, %r15
	jz	.LDotRed
.LDotT:
	vmovsd	(%r8,%rdi), %xmm2
	vmulsd	(%r9,%rdi), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4
	addq	$8, %rdi
	decq	%r15
	jnz	.LDotT
.LDotRed:
	vaddpd	%ymm1, %ymm0, %ymm2
	vextractf128	$1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm4, %xmm2, %xmm3		# %xmm3 = p.q

	# ---------------- alpha = rr / (p.q) ----------------
	vmovsd	-136(%rbp), %xmm0
	vdivsd	%xmm3, %xmm0, %xmm0
	vmovsd	%xmm0, -176(%rbp)		# alpha

	# ---------------- x += alpha*p ; r -= alpha*q ; rr_new = r.r ----------------
	vbroadcastsd	-176(%rbp), %ymm0		# alpha
	movq	-88(%rbp), %r8			# x
	movq	-120(%rbp), %r9			# p
	movq	-112(%rbp), %r10		# r
	movq	-128(%rbp), %r11		# q
	movq	-104(%rbp), %rdx
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	movq	%rdx, %rax
	andq	$-8, %rax
	xorq	%rdi, %rdi
	testq	%rax, %rax
	jz	.LUpdTail
	movq	%rax, %r14
.LUpd8:
	vmovupd	(%r8,%rdi), %ymm1
	vmovupd	(%r9,%rdi), %ymm5
	vmulpd	%ymm0, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1		# x + alpha*p
	vmovupd	%ymm1, (%r8,%rdi)
	vmovupd	(%r10,%rdi), %ymm1
	vmovupd	(%r11,%rdi), %ymm5
	vmulpd	%ymm0, %ymm5, %ymm5
	vsubpd	%ymm5, %ymm1, %ymm1		# r - alpha*q
	vmovupd	%ymm1, (%r10,%rdi)
	vmulpd	%ymm1, %ymm1, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2

	vmovupd	32(%r8,%rdi), %ymm1
	vmovupd	32(%r9,%rdi), %ymm5
	vmulpd	%ymm0, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmovupd	%ymm1, 32(%r8,%rdi)
	vmovupd	32(%r10,%rdi), %ymm1
	vmovupd	32(%r11,%rdi), %ymm5
	vmulpd	%ymm0, %ymm5, %ymm5
	vsubpd	%ymm5, %ymm1, %ymm1
	vmovupd	%ymm1, 32(%r10,%rdi)
	vmulpd	%ymm1, %ymm1, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3

	addq	$64, %rdi
	subq	$8, %r14
	jnz	.LUpd8
.LUpdTail:
	movq	%rdx, %r15
	subq	%rax, %r15
	testq	%r15, %r15
	jz	.LUpdRed
.LUpdT:
	vmovsd	(%r8,%rdi), %xmm1
	vmulsd	(%r9,%rdi), %xmm0, %xmm5	# alpha*p
	vaddsd	%xmm5, %xmm1, %xmm1
	vmovsd	%xmm1, (%r8,%rdi)
	vmovsd	(%r10,%rdi), %xmm1
	vmulsd	(%r11,%rdi), %xmm0, %xmm5	# alpha*q
	vsubsd	%xmm5, %xmm1, %xmm1
	vmovsd	%xmm1, (%r10,%rdi)
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm4, %xmm4
	addq	$8, %rdi
	decq	%r15
	jnz	.LUpdT
.LUpdRed:
	vaddpd	%ymm3, %ymm2, %ymm2
	vextractf128	$1, %ymm2, %xmm1
	vaddpd	%xmm1, %xmm2, %xmm2
	vhaddpd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm4, %xmm2, %xmm2
	vmovsd	%xmm2, -184(%rbp)		# rr_new

	# ---------------- beta = rr_new / rr ----------------
	vmovsd	-184(%rbp), %xmm0
	vmovsd	-136(%rbp), %xmm1
	vdivsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, -192(%rbp)		# beta

	# ---------------- p = r + beta*p ----------------
	vbroadcastsd	-192(%rbp), %ymm0		# beta
	movq	-112(%rbp), %r8			# r
	movq	-120(%rbp), %r9			# p
	movq	-104(%rbp), %rdx
	movq	%rdx, %rax
	andq	$-8, %rax
	xorq	%rdi, %rdi
	testq	%rax, %rax
	jz	.LPpTail
	movq	%rax, %r14
.LPp8:
	vmovupd	(%r8,%rdi), %ymm1
	vmovupd	(%r9,%rdi), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r9,%rdi)
	vmovupd	32(%r8,%rdi), %ymm1
	vmovupd	32(%r9,%rdi), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, 32(%r9,%rdi)
	addq	$64, %rdi
	subq	$8, %r14
	jnz	.LPp8
.LPpTail:
	movq	%rdx, %r15
	subq	%rax, %r15
	testq	%r15, %r15
	jz	.LPpRed
.LPpT:
	vmovsd	(%r8,%rdi), %xmm1
	vmulsd	(%r9,%rdi), %xmm0, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%r9,%rdi)
	addq	$8, %rdi
	decq	%r15
	jnz	.LPpT
.LPpRed:
	vmovsd	-184(%rbp), %xmm0
	vmovsd	%xmm0, -136(%rbp)		# rr = rr_new
	jmp	.Liters

# ---------------------------------------------------------------
.Ldone:
	vmovsd	-136(%rbp), %xmm0
	addq	$216, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	cg, .-cg
	.section	.note.GNU-stack,"",@progbits
