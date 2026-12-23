# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# Computes E = A*B, F = C*D, G = E*F.
# AVX (256-bit), no AVX-512, no external calls.

	.text

# ---------------------------------------------------------------------------
# MATMUL: X(p x q) = Y(p x r) * Z(r x q)
# Parameters: rdi = p, rsi = r (inner dimension), rdx = q (row length),
#             rcx = X, r8 = Y, r9 = Z
# Clobbers: rbx, rbp, r12, r13, r14, r15, rax, r10, ymm0-ymm2
# Preserves: rdi, rsi, rdx, rcx, r8, r9
# Register usage inside:
#   rbx = row index i, r13 = row i of X (advances 8*q), r14 = row i of Y
#   (advances 8*r), rbp = inner index k, r15 = current row of Z (advances
#   8*q), r12 = start of Z, rax = column index j, r10 = q & -4,
#   ymm0 = broadcast of Y[i][k], ymm1/ymm2 = temporaries.
# ---------------------------------------------------------------------------
.macro MATMUL
	movq	%rcx, %r13			# r13 = X
	movq	%r8,  %r14			# r14 = Y
	movq	%r9,  %r12			# r12 = Z
	movq	%rdx, %r10			# r10 = q
	andq	$-4,  %r10			# r10 = q & -4
	xorl	%ebx, %ebx			# i = 0
.Lrow\@:
	# ---- zero row i of X (vector part) ----
	xorl	%eax, %eax
.Lzv\@:
	cmpq	%r10, %rax
	jae	.Lzs\@
	vxorpd	%ymm1, %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Lzv\@
.Lzs\@:
	# ---- zero row i of X (scalar tail) ----
	cmpq	%rdx, %rax
	jae	.Lzk\@
	vxorps	%xmm1, %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.Lzs\@
.Lzk\@:
	# ---- accumulate over k ----
	movq	%r12, %r15			# r15 = row 0 of Z
	xorl	%ebp, %ebp			# k = 0
.Lk\@:
	cmpq	%rsi, %rbp
	jae	.Lrowdone\@
	vbroadcastsd (%r14,%rbp,8), %ymm0	# ymm0 = Y[i][k]
	xorl	%eax, %eax
.Ljv\@:
	# vector part: j = 0 .. q&-4 step 4
	cmpq	%r10, %rax
	jae	.Ljs\@
	vmovupd	(%r13,%rax,8), %ymm1
	vmulpd	(%r15,%rax,8), %ymm0, %ymm2
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%r13,%rax,8)
	addq	$4, %rax
	jmp	.Ljv\@
.Ljs\@:
	# scalar tail: j = q&-4 .. q
	cmpq	%rdx, %rax
	jae	.Ljdone\@
	vmovsd	(%r13,%rax,8), %xmm1
	vmulsd	(%r15,%rax,8), %xmm0, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	%xmm1, (%r13,%rax,8)
	addq	$1, %rax
	jmp	.Ljs\@
.Ljdone\@:
	leaq	(%r15,%rdx,8), %r15		# next row of Z (+= 8*q)
	addq	$1, %rbp			# k++
	jmp	.Lk\@
.Lrowdone\@:
	leaq	(%r13,%rdx,8), %r13		# next row of X (+= 8*q)
	leaq	(%r14,%rsi,8), %r14		# next row of Y (+= 8*r)
	addq	$1, %rbx			# i++
	cmpq	%rdi, %rbx
	jb	.Lrow\@
.endm

	.globl	mm3
	.type	mm3, @function
mm3:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r9			# save E
	pushq	%r8			# save nm
	pushq	%rcx			# save nl
	pushq	%rdi			# save ni
	# Stack layout now (%rsp):
	#   0: ni    8: nl   16: nm   24: E
	#  32: r15  40: r14  48: r13  56: r12  64: rbx  72: rbp
	#  80: return address
	#  88: A    96: B   104: F   112: C   120: D   128: G
	# On entry rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=nm, r9=E.

	# ---------------- Product 1: E (ni x nj) = A (ni x nk) * B (nk x nj)
	# The macro wants rdi = p = ni, rsi = r = nk, rdx = q = nj.
	# On entry rsi = nj and rdx = nk, so swap them.
	xchgq	%rsi, %rdx		# rsi = nk = r, rdx = nj = q
	# rdi = ni = p (already correct)
	movq	24(%rsp),  %rcx		# X = E
	movq	88(%rsp),  %r8		# Y = A
	movq	96(%rsp),  %r9		# Z = B
	MATMUL
	# After the macro: rdi = ni, rsi = nk, rdx = nj (all preserved by macro)

	# ---------------- Product 2: F (nj x nl) = C (nj x nm) * D (nm x nl)
	# Macro wants rdi = p = nj, rsi = r = nm, rdx = q = nl.
	movq	%rdx, %rdi		# p = nj (nj is in rdx after product 1)
	movq	16(%rsp), %rsi		# r = nm
	movq	8(%rsp),  %rdx		# q = nl
	movq	104(%rsp), %rcx		# X = F
	movq	112(%rsp), %r8		# Y = C
	movq	120(%rsp), %r9		# Z = D
	MATMUL
	# After the macro: rdi = nj, rsi = nm, rdx = nl (preserved)

	# ---------------- Product 3: G (ni x nl) = E (ni x nj) * F (nj x nl)
	# Macro wants rdi = p = ni, rsi = r = nj, rdx = q = nl.
	movq	%rdi, %rsi		# r = nj (nj is in rdi after product 2)
	movq	0(%rsp),  %rdi		# p = ni
	# rdx = nl = q (still holds nl from product 2)
	movq	128(%rsp), %rcx		# X = G
	movq	24(%rsp),  %r8		# Y = E
	movq	104(%rsp), %r9		# Z = F
	MATMUL

	vzeroupper
	popq	%rdi
	popq	%rcx
	popq	%r8
	popq	%r9
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	mm3, . - mm3
