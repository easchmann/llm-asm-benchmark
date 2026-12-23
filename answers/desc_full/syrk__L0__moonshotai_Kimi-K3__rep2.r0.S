	.text
	.globl	syrk
	.type	syrk, @function

# void syrk(long n, long m, double alpha, double beta,
#           double *C, const double *A)
#
# System V AMD64 ABI:
#   rdi  = n          rsi  = m
#   xmm0 = alpha      xmm1 = beta
#   rdx  = C          rcx  = A
#
# Semantics (lower triangle of C only):
#   for i in [0,n):
#     for j in [0,i]:            C[i*n+j] *= beta
#     for k in [0,m):
#       for j in [0,i]:          C[i*n+j] += alpha*A[i*m+k]*A[j*m+k]
#
# The accumulation is done with strictly the same per-element operation
# order as the C source (alpha*A[i,k] rounded, times A[j,k] rounded,
# plus C rounded) using separate vmulsd/vaddsd (no FMA contraction).
# The 4-way unrolling over j only interleaves independent elements.
#
# Register usage inside:
#   rbx = i            r12 = n         r13 = m
#   r14 = C (base)     r15 = A (base)
#   rdi = Crow  = &C[i*n]
#   rcx = Arow  = &A[i*m]
#   r8  = k            r10 = m*8 (row stride of A in bytes)
#   rdx = i+1 (element count of the row)
#   rbp = (i+1) & ~3 (4-unrolled bound)
#   rax = j            r9/r11 = walk pointers into A
#   xmm12/ymm12 = alpha (scalar / broadcast)
#   xmm13/ymm13 = beta  (scalar / broadcast)

syrk:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# m
	movq	%rdx, %r14		# C
	movq	%rcx, %r15		# A

	vbroadcastsd %xmm0, %ymm12	# alpha in every lane
	vbroadcastsd %xmm1, %ymm13	# beta  in every lane

	xorl	%ebx, %ebx		# i = 0
	movq	%r14, %rdi		# Crow = C + 0*n
	movq	%r15, %rcx		# Arow = A + 0*m

.Li_loop:
	# ---------------------------------------------------------
	# Step 1: Crow[j] *= beta for j = 0 .. i   (count = i+1)
	# ---------------------------------------------------------
	leaq	1(%rbx), %rdx		# count
	movq	%rdx, %rbp
	andq	$-4, %rbp		# count4 = count & ~3
	xorl	%eax, %eax		# j = 0
.Lbeta4:
	cmpq	%rbp, %rax
	jae	.Lbeta1
	vmovupd	(%rdi,%rax,8), %ymm0
	vmulpd	%ymm13, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdi,%rax,8)
	addq	$4, %rax
	jmp	.Lbeta4
.Lbeta1:
	cmpq	%rdx, %rax
	jae	.Lacc_init
	vmovsd	(%rdi,%rax,8), %xmm0
	vmulsd	%xmm13, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdi,%rax,8)
	incq	%rax
	jmp	.Lbeta1

	# ---------------------------------------------------------
	# Step 2: for k: f = alpha*Arow[k]
	#          for j = 0 .. i: Crow[j] += f * A[j*m + k]
	# ---------------------------------------------------------
.Lacc_init:
	leaq	(,%r13,8), %r10		# A row stride in bytes
	xorl	%r8d, %r8d		# k = 0
.Lk_loop:
	cmpq	%r13, %r8
	jae	.Lnext_i

	vmovsd	(%rcx,%r8,8), %xmm1	# A[i*m + k]
	vmulsd	%xmm12, %xmm1, %xmm1	# f = alpha * A[i*m + k]

	leaq	(%r15,%r8,8), %r9	# r9 = &A[0*m + k]
	xorl	%eax, %eax		# j = 0
.Lj4:
	cmpq	%rbp, %rax		# while j+4 <= count
	jae	.Lj1

	vmovsd	(%r9), %xmm2		# A[(j+0)*m + k]
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%rdi,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi,%rax,8)

	vmovsd	(%r9,%r10), %xmm3	# A[(j+1)*m + k]
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	8(%rdi,%rax,8), %xmm3, %xmm3
	vmovsd	%xmm3, 8(%rdi,%rax,8)

	leaq	(%r9,%r10,2), %r11
	vmovsd	(%r11), %xmm4		# A[(j+2)*m + k]
	vmulsd	%xmm1, %xmm4, %xmm4
	vaddsd	16(%rdi,%rax,8), %xmm4, %xmm4
	vmovsd	%xmm4, 16(%rdi,%rax,8)

	vmovsd	(%r11,%r10), %xmm5	# A[(j+3)*m + k]
	vmulsd	%xmm1, %xmm5, %xmm5
	vaddsd	24(%rdi,%rax,8), %xmm5, %xmm5
	vmovsd	%xmm5, 24(%rdi,%rax,8)

	leaq	(%r9,%r10,4), %r9	# advance 4 rows of A
	addq	$4, %rax
	jmp	.Lj4
.Lj1:
	cmpq	%rdx, %rax		# remainder: while j < count
	jae	.Lk_next
	vmovsd	(%r9), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%rdi,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdi,%rax,8)
	addq	%r10, %r9		# next row of A
	incq	%rax
	jmp	.Lj1
.Lk_next:
	incq	%r8
	jmp	.Lk_loop

.Lnext_i:
	incq	%rbx
	leaq	(%rdi,%r12,8), %rdi	# Crow += n elements
	leaq	(%rcx,%r13,8), %rcx	# Arow += m elements
	cmpq	%r12, %rbx
	jl	.Li_loop

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	syrk, .-syrk
	.section .note.GNU-stack,"",@progbits
