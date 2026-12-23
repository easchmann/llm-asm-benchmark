# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# tmp = alpha * A * B ;  D = beta * D + tmp * C
# AVX / AVX2, no AVX-512, no calls.

	.text
	.globl mm2
	.type mm2, @function
mm2:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# after 6 pushes: B at 56(%rsp), C at 64(%rsp), D at 72(%rsp)
	movq 56(%rsp), %r10		# B
	movq 64(%rsp), %r11		# C
	movq 72(%rsp), %r12		# D

	# ymm3 = beta broadcast (used in phase 2)
	vbroadcastsd %xmm1, %ymm3

	# ---------------- Phase 1: tmp[i][j] = sum_k alpha*A[i][k]*B[k][j]
	# rbx = i, r13 = row i of tmp (stride 8*nj), r14 = row i of A (stride 8*nk)
	# rbp = k, r15 = row k of B (stride 8*nj), rax = j, r9 = nj & -4
	movq %r9, %r14		# A row 0
	movq %r8, %r13		# tmp row 0
	movq %rsi, %r9
	andq $-4, %r9		# nj & -4
	xorl %ebx, %ebx

.Lrow1:
	# zero tmp row i
	vxorpd %xmm4, %xmm4, %xmm4
	xorl %eax, %eax
.Lzv:
	cmpq %r9, %rax
	jae .Lzs
	vmovupd %ymm4, (%r13,%rax,8)
	addq $4, %rax
	jmp .Lzv
.Lzs:
	cmpq %rsi, %rax
	jae .Lkpre
	vmovsd %xmm4, (%r13,%rax,8)
	incq %rax
	jmp .Lzs

.Lkpre:
	movq %r10, %r15		# B row 0 (must be reset for every row i)
	xorl %ebp, %ebp		# k = 0
.Lk:
	cmpq %rdx, %rbp
	jae .Lkend
	# s = alpha * A[i][k]; broadcast
	vmulsd (%r14,%rbp,8), %xmm0, %xmm2
	vbroadcastsd %xmm2, %ymm2
	xorl %eax, %eax		# j = 0
.Ljv:
	cmpq %r9, %rax
	jae .Ljs
	vmovupd (%r13,%rax,8), %ymm4
	vmulpd (%r15,%rax,8), %ymm2, %ymm5
	vaddpd %ymm5, %ymm4, %ymm4
	vmovupd %ymm4, (%r13,%rax,8)
	addq $4, %rax
	jmp .Ljv
.Ljs:
	cmpq %rsi, %rax
	jae .Lkd
	vmovsd (%r13,%rax,8), %xmm4
	vmulsd (%r15,%rax,8), %xmm2, %xmm5
	vaddsd %xmm5, %xmm4, %xmm4
	vmovsd %xmm4, (%r13,%rax,8)
	incq %rax
	jmp .Ljs
.Lkd:
	shlq $3, %rax		# rax == nj -> 8*nj
	addq %rax, %r15		# next B row
	incq %rbp
	jmp .Lk

.Lkend:
	movq %rsi, %rax
	shlq $3, %rax
	addq %rax, %r13		# next tmp row (8*nj)
	movq %rdx, %rax
	shlq $3, %rax
	addq %rax, %r14		# next A row (8*nk)
	incq %rbx
	cmpq %rdi, %rbx
	jl .Lrow1

	# ---------------- Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
	# rbx = i, r13 = row i of tmp (stride 8*nj), r14 = row i of D (stride 8*nl)
	# rbp = j (index into tmp/C rows), r15 = row j of C (stride 8*nl), rax = column l
	movq %rcx, %r9
	andq $-4, %r9		# nl & -4
	movq %r8, %r13		# tmp row 0
	movq %r12, %r14		# D row 0
	xorl %ebx, %ebx

.Lrow2:
	# scale D row i by beta
	xorl %eax, %eax
.Ldv:
	cmpq %r9, %rax
	jae .Lds
	vmulpd (%r14,%rax,8), %ymm3, %ymm4
	vmovupd %ymm4, (%r14,%rax,8)
	addq $4, %rax
	jmp .Ldv
.Lds:
	cmpq %rcx, %rax
	jae .Ldj
	vmulsd (%r14,%rax,8), %xmm1, %xmm4
	vmovsd %xmm4, (%r14,%rax,8)
	incq %rax
	jmp .Lds

.Ldj:
	xorl %ebp, %ebp		# j = 0
	movq %r11, %r15		# C row 0 (reset for every j)
.Lj2:
	cmpq %rsi, %rbp
	jae .Lj2d
	vbroadcastsd (%r13,%rbp,8), %ymm2	# tmp[i][j]
	xorl %eax, %eax		# l = 0
.Llv:
	cmpq %r9, %rax
	jae .Lls
	vmovupd (%r14,%rax,8), %ymm4
	vmulpd (%r15,%rax,8), %ymm2, %ymm5
	vaddpd %ymm5, %ymm4, %ymm4
	vmovupd %ymm4, (%r14,%rax,8)
	addq $4, %rax
	jmp .Llv
.Lls:
	cmpq %rcx, %rax
	jae .Lld
	vmovsd (%r14,%rax,8), %xmm4
	vmulsd (%r15,%rax,8), %xmm2, %xmm5
	vaddsd %xmm5, %xmm4, %xmm4
	vmovsd %xmm4, (%r14,%rax,8)
	incq %rax
	jmp .Lls
.Lld:
	movq %rcx, %rax
	shlq $3, %rax
	addq %rax, %r15		# next C row (8*nl)
	incq %rbp
	jmp .Lj2

.Lj2d:
	movq %rsi, %rax
	shlq $3, %rax
	addq %rax, %r13		# next tmp row (8*nj)
	movq %rcx, %rax
	shlq $3, %rax
	addq %rax, %r14		# next D row (8*nl)
	incq %rbx
	cmpq %rdi, %rbx
	jl .Lrow2

	vzeroupper
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret
	.size mm2, .-mm2
