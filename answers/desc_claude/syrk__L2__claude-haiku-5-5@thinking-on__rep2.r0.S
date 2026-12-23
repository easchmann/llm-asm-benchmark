# syrk: C = alpha * A * A^T + beta * C, lower triangle (j <= i) only.
# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#   rdi = n, rsi = m, xmm0 = alpha, xmm1 = beta, rdx = C, rcx = A
#
# Uses AVX (VEX-encoded, no FMA). Each (i,j) entry is a dot product of
# rows i and j of A (both contiguous, row-major), vectorized 8 doubles
# per iteration with two YMM accumulators, then a 4-wide step, then a scalar tail.

	.text
	.globl	syrk
	.type	syrk, @function
syrk:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	mov	%rdi, %r8                  # r8  = n
	mov	%rsi, %r9                  # r9  = m
	shl	$3, %r9                    # r9  = row stride of A in bytes (m*8)
	mov	%rdx, %r10                 # r10 = C
	mov	%rcx, %r11                 # r11 = A
	vmovaps	%xmm0, %xmm14              # xmm14 = alpha
	vmovaps	%xmm1, %xmm15              # xmm15 = beta
	mov	%r9, %rsi
	and	$-64, %rsi                 # rsi = bulk length in bytes (multiple of 64)
	xor	%ebx, %ebx                 # rbx = i = 0

.Li:
	cmp	%r8, %rbx
	jae	.Ldone
	mov	%rbx, %r13
	imul	%r9, %r13
	add	%r11, %r13                 # r13 = &A[i][0]
	mov	%rbx, %r15
	imul	%r8, %r15
	shl	$3, %r15
	add	%r10, %r15                 # r15 = &C[i][0]
	xor	%r12d, %r12d               # r12 = j = 0

.Lj:
	cmp	%rbx, %r12
	ja	.Lnexti                    # j > i: next row
	mov	%r12, %r14
	imul	%r9, %r14
	add	%r11, %r14                 # r14 = &A[j][0]

	vxorpd	%ymm0, %ymm0, %ymm0        # accumulator 0
	vxorpd	%ymm1, %ymm1, %ymm1        # accumulator 1
	vxorpd	%xmm13, %xmm13, %xmm13     # scalar tail accumulator
	xor	%ebp, %ebp                 # rbp = byte offset along k

.Lk8:
	cmp	%rsi, %rbp
	jae	.Lk4
	vmovupd	(%r13,%rbp), %ymm2
	vmulpd	(%r14,%rbp), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	32(%r13,%rbp), %ymm3
	vmulpd	32(%r14,%rbp), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	add	$64, %rbp
	jmp	.Lk8

.Lk4:
	lea	32(%rbp), %rax
	cmp	%r9, %rax
	ja	.Lk1                       # fewer than 4 doubles left
	vmovupd	(%r13,%rbp), %ymm2
	vmulpd	(%r14,%rbp), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	add	$32, %rbp

.Lk1:
	cmp	%r9, %rbp
	jae	.Lred
	vmovsd	(%r13,%rbp), %xmm2
	vmulsd	(%r14,%rbp), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm13, %xmm13
	add	$8, %rbp
	jmp	.Lk1

.Lred:
	vaddpd	%ymm1, %ymm0, %ymm0        # merge accumulators
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0        # xmm0[0] = horizontal sum
	vaddsd	%xmm13, %xmm0, %xmm0       # xmm0 = s = dot(A_i, A_j)

	vmulsd	%xmm14, %xmm0, %xmm0       # alpha * s
	vmulsd	(%r15,%r12,8), %xmm15, %xmm2   # beta * C[i][j]
	vaddsd	%xmm2, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%r12,8)       # C[i][j] = result

	inc	%r12
	jmp	.Lj

.Lnexti:
	inc	%rbx
	jmp	.Li

.Ldone:
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret
	.size	syrk, .-syrk

	.section	.note.GNU-stack,"",@progbits
