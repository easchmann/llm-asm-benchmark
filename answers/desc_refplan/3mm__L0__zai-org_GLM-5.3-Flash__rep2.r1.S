# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D, double *G)
#
# System V AMD64 args:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl, r8 = nm, r9 = E,
#   stack: 8(%rsp)=A, 16(%rsp)=B, 24(%rsp)=F, 32(%rsp)=C,
#          40(%rsp)=D, 48(%rsp)=G   (at entry, return addr at 0(%rsp))
#
# Computes:
#   E = A * B        (ni x nk) * (nk x nj)
#   F = C * D        (nj x nm) * (nm x nl)
#   G = E * F        (ni x nj) * (nj x nl)
#
# Each product uses the same loop nest: for each row i of X we zero
# the row, then for each k broadcast Y[i][k] and do an AVX row update
# X[i][j] += Y[i][k] * Z[k][j].  Vector loops are PRE-tested against
# r10 = q & -4 so that nothing is written when q < 4.

	.section .text
	.globl mm3
	.type mm3, @function
	.p2align 4
mm3:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	# stack args are now at 56,64,72,80,88,96(%rsp)

# ------------------------------------------------------------------
# Product 1: E(ni x nj) = A(ni x nk) * B(nk x nj)
#   p = rdi (ni), r = rdx (nk), q = rsi (nj)
#   X = r9 (E), Y = A, Z = B
#   rbx = i, r13 -> row i of X, r14 -> row i of Y,
#   rbp = k, r15 -> row k of Z, r12 = Z base,
#   rax = j, r10 = q & -4, r11 = q
# ------------------------------------------------------------------
	movq 56(%rsp), %r14		/* Y = A */
	movq 64(%rsp), %r12		/* Z = B */
	movq %rsi, %r11			/* q = nj */
	movq %rsi, %r10
	andq $-4, %r10			/* r10 = q & -4 */
	movq %r9, %r13			/* r13 -> row 0 of E */
	xorl %ebx, %ebx			/* i = 0 */
.L1row:
	/* zero row i of E (pre-tested vector loop, then scalar tail) */
	xorl %eax, %eax
	vxorpd %ymm1, %ymm1, %ymm1
	cmpq %r10, %rax
	jae .L1zs
.L1zv:
	vmovupd %ymm1, (%r13,%rax,8)
	addq $4, %rax
	cmpq %r10, %rax
	jb .L1zv
.L1zs:
	cmpq %r11, %rax
	jae .L1zd
	vmovsd %xmm1, (%r13,%rax,8)
	incq %rax
	jmp .L1zs
.L1zd:
	movq %r12, %r15			/* r15 -> row 0 of B */
	xorl %ebp, %ebp			/* k = 0 */
.L1k:
	cmpq %rdx, %rbp			/* k < nk ? */
	jae .L1rdone
	vbroadcastsd (%r14,%rbp,8), %ymm0  /* ymm0 = A[i][k] */
	xorl %eax, %eax			/* j = 0 */
	cmpq %r10, %rax
	jae .L1t
.L1v:
	vmulpd (%r15,%rax,8), %ymm0, %ymm2
	vaddpd (%r13,%rax,8), %ymm2, %ymm1
	vmovupd %ymm1, (%r13,%rax,8)
	addq $4, %rax
	cmpq %r10, %rax
	jb .L1v
.L1t:
	cmpq %r11, %rax			/* scalar tail */
	jae .L1kdone
	vmulsd (%r15,%rax,8), %xmm0, %xmm1
	vaddsd (%r13,%rax,8), %xmm1, %xmm1
	vmovsd %xmm1, (%r13,%rax,8)
	incq %rax
	jmp .L1t
.L1kdone:
	movq %r11, %rax
	shlq $3, %rax
	addq %rax, %r15			/* next row of B */
	incq %rbp
	jmp .L1k
.L1rdone:
	movq %r11, %rax
	shlq $3, %rax
	addq %rax, %r13			/* next row of E */
	movq %rdx, %rax
	shlq $3, %rax
	addq %rax, %r14			/* next row of A */
	incq %rbx
	cmpq %rdi, %rbx
	jb .L1row

# ------------------------------------------------------------------
# Product 2: F(nj x nl) = C(nj x nm) * D(nm x nl)
#   p = rsi (nj), r = r8 (nm), q = rcx (nl)
#   X = F, Y = C, Z = D
# ------------------------------------------------------------------
	movq 72(%rsp), %r13		/* r13 -> row 0 of F */
	movq 80(%rsp), %r14		/* Y = C */
	movq 88(%rsp), %r12		/* Z = D */
	movq %rcx, %r11			/* q = nl */
	movq %rcx, %r10
	andq $-4, %r10
	xorl %ebx, %ebx			/* i = 0 */
.L2row:
	/* zero row i of F */
	xorl %eax, %eax
	vxorpd %ymm1, %ymm1, %ymm1
	cmpq %r10, %rax
	jae .L2zs
.L2zv:
	vmovupd %ymm1, (%r13,%rax,8)
	addq $4, %rax
	cmpq %r10, %rax
	jb .L2zv
.L2zs:
	cmpq %r11, %rax
	jae .L2zd
	vmovsd %xmm1, (%r13,%rax,8)
	incq %rax
	jmp .L2zs
.L2zd:
	movq %r12, %r15			/* r15 -> row 0 of D */
	xorl %ebp, %ebp			/* k = 0 */
.L2k:
	cmpq %r8, %rbp			/* k < nm ? */
	jae .L2rdone
	vbroadcastsd (%r14,%rbp,8), %ymm0  /* ymm0 = C[i][k] */
	xorl %eax, %eax			/* j = 0 */
	cmpq %r10, %rax
	jae .L2t
.L2v:
	vmulpd (%r15,%rax,8), %ymm0, %ymm2
	vaddpd (%r13,%rax,8), %ymm2, %ymm1
	vmovupd %ymm1, (%r13,%rax,8)
	addq $4, %rax
	cmpq %r10, %rax
	jb .L2v
.L2t:
	cmpq %r11, %rax			/* scalar tail */
	jae .L2kdone
	vmulsd (%r15,%rax,8), %xmm0, %xmm1
	vaddsd (%r13,%rax,8), %xmm1, %xmm1
	vmovsd %xmm1, (%r13,%rax,8)
	incq %rax
	jmp .L2t
.L2kdone:
	movq %r11, %rax
	shlq $3, %rax
	addq %rax, %r15			/* next row of D */
	incq %rbp
	jmp .L2k
.L2rdone:
	movq %r11, %rax
	shlq $3, %rax
	addq %rax, %r13			/* next row of F */
	movq %r8, %rax
	shlq $3, %rax
	addq %rax, %r14			/* next row of C */
	incq %rbx
	cmpq %rsi, %rbx
	jb .L2row

# ------------------------------------------------------------------
# Product 3: G(ni x nl) = E(ni x nj) * F(nj x nl)
#   p = rdi (ni), r = rsi (nj), q = rcx (nl)
#   X = G, Y = E (r9), Z = F
# ------------------------------------------------------------------
	movq 96(%rsp), %r13		/* r13 -> row 0 of G */
	movq %r9, %r14			/* Y = E */
	movq 72(%rsp), %r12		/* Z = F */
	movq %rcx, %r11			/* q = nl */
	movq %rcx, %r10
	andq $-4, %r10
	xorl %ebx, %ebx			/* i = 0 */
.L3row:
	/* zero row i of G */
	xorl %eax, %eax
	vxorpd %ymm1, %ymm1, %ymm1
	cmpq %r10, %rax
	jae .L3zs
.L3zv:
	vmovupd %ymm1, (%r13,%rax,8)
	addq $4, %rax
	cmpq %r10, %rax
	jb .L3zv
.L3zs:
	cmpq %r11, %rax
	jae .L3zd
	vmovsd %xmm1, (%r13,%rax,8)
	incq %rax
	jmp .L3zs
.L3zd:
	movq %r12, %r15			/* r15 -> row 0 of F */
	xorl %ebp, %ebp			/* k = 0 */
.L3k:
	cmpq %rsi, %rbp			/* k < nj ? */
	jae .L3rdone
	vbroadcastsd (%r14,%rbp,8), %ymm0  /* ymm0 = E[i][k] */
	xorl %eax, %eax			/* j = 0 */
	cmpq %r10, %rax
	jae .L3t
.L3v:
	vmulpd (%r15,%rax,8), %ymm0, %ymm2
	vaddpd (%r13,%rax,8), %ymm2, %ymm1
	vmovupd %ymm1, (%r13,%rax,8)
	addq $4, %rax
	cmpq %r10, %rax
	jb .L3v
.L3t:
	cmpq %r11, %rax			/* scalar tail */
	jae .L3kdone
	vmulsd (%r15,%rax,8), %xmm0, %xmm1
	vaddsd (%r13,%rax,8), %xmm1, %xmm1
	vmovsd %xmm1, (%r13,%rax,8)
	incq %rax
	jmp .L3t
.L3kdone:
	movq %r11, %rax
	shlq $3, %rax
	addq %rax, %r15			/* next row of F */
	incq %rbp
	jmp .L3k
.L3rdone:
	movq %r11, %rax
	shlq $3, %rax
	addq %rax, %r13			/* next row of G */
	movq %rsi, %rax
	shlq $3, %rax
	addq %rax, %r14			/* next row of E */
	incq %rbx
	cmpq %rdi, %rbx
	jb .L3row

	vzeroupper
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret
	.size mm3, . - mm3
