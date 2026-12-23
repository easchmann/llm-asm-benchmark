# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# System V x86-64 calling convention:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   r8  = C
#   r9  = A
#
# C is an n x n matrix, A is an n x m matrix, both row-major.
# C = alpha * A * A^T + beta * C on the lower triangle (j <= i).

	.text
	.globl syrk
	.type syrk, @function

syrk:
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %rbp

	movq    %rdi, %r12      # r12 = n
	movq    %rsi, %r13      # r13 = m
	movq    %r8,  %r14      # r14 = C
	movq    %r9,  %r15      # r15 = A
	movapd  %xmm0, %xmm10   # xmm10 = alpha
	movapd  %xmm1, %xmm11   # xmm11 = beta

	movq    $0, %rbp        # i = 0

.Lrow_loop:
	cmpq    %r12, %rbp
	jge     .Ldone

	# i = rbp
	# j = 0 to i
	movq    $0, %rax        # j = 0

.Lcol_loop:
	cmpq    %rbp, %rax
	jg      .Lnext_i

	# j = rax
	# Compute dot product of A row i and A row j
	# A row i starts at A + i*m*8
	# A row j starts at A + j*m*8

	movq    %r13, %rcx
	imulq   %rbp, %rcx
	leaq    (%r15, %rcx, 8), %rbx   # rbx = &A[i*m]

	movq    %r13, %rcx
	imulq   %rax, %rcx
	leaq    (%r15, %rcx, 8), %rcx   # rcx = &A[j*m]

	# Accumulate dot product
	xorpd   %xmm2, %xmm2            # dot = 0

	movq    %r13, %rdx              # k = 0, count = m
.Ldot_loop:
	testq   %rdx, %rdx
	jz      .Ldot_done

	movsd   (%rbx), %xmm0           # A[i][k]
	movsd   (%rcx), %xmm1           # A[j][k]
	mulsd   %xmm1, %xmm0            # A[i][k] * A[j][k]
	addsd   %xmm0, %xmm2            # dot += ...

	addq    $8, %rbx
	addq    $8, %rcx
	decq    %rdx
	jmp     .Ldot_loop

.Ldot_done:
	# Now update C[i][j]
	# C[i][j] is at C + i*n*8 + j*8
	movq    %r12, %rdx
	imulq   %rbp, %rdx
	leaq    (%r14, %rdx, 8), %rdx   # rdx = &C[i*n]

	leaq    (%rdx, %rax, 8), %rdx   # rdx = &C[i*n + j]

	# Load old C[i][j]
	movsd   (%rdx), %xmm0

	# C[i][j] = alpha * dot + beta * C[i][j]
	movapd  %xmm2, %xmm3            # save dot
	mulsd   %xmm10, %xmm3           # alpha * dot
	mulsd   %xmm11, %xmm0           # beta * C[i][j]
	addsd   %xmm0, %xmm3            # alpha*dot + beta*C[i][j]

	# Store back
	movsd   %xmm3, (%rdx)

	# Next j
	addq    $1, %rax
	jmp     .Lcol_loop

.Lnext_i:
	addq    $1, %rbp
	jmp     .Lrow_loop

.Ldone:
	popq    %rbp
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

.size syrk, .-syrk
