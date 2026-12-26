	.text
	.globl	trmm
	.type	trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#   m     -> %rdi
#   n     -> %rsi
#   alpha -> %xmm0
#   A     -> %rdx
#   B     -> %rcx
#
# for i = 0..m-1:
#     for j = 0..n-1:
#         acc = B[i*n+j]
#         for k = i+1..m-1:  acc += A[k*m+i] * B[k*n+j]
#         B[i*n+j] = alpha * acc
#
# Rows k > i are untouched when row i is processed (i ascends), so the
# original values of B are used, matching the reference loop nest exactly.

trmm:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	testq	%rdi, %rdi
	jle	.Lret
	testq	%rsi, %rsi
	jle	.Lret

	vbroadcastsd %xmm0, %ymm15		# alpha in all lanes

	movq	%rsi, %r9
	shlq	$3, %r9				# n*8  (row stride of B, bytes)
	movq	%rdi, %r10
	shlq	$3, %r10			# m*8  (row stride of A, bytes)

	movq	%rcx, %r12			# r12 = &B[i*n]        (i = 0)
	movq	%rcx, %r14
	addq	%r9,  %r14			# r14 = &B[(i+1)*n]
	movq	%rdx, %r13
	addq	%r10, %r13			# r13 = &A[(i+1)*m + i]
	movq	%rdi, %r11
	decq	%r11				# r11 = kcount = m-1-i
	xorl	%r8d, %r8d			# r8  = i

#=============================== outer i loop ===============================
.Louter:
	movq	%rsi, %r15			# remaining columns
	xorl	%eax, %eax			# byte offset into the rows

#--------------------------- 16 doubles per step ---------------------------
.Lj16:
	cmpq	$16, %r15
	jl	.Lj8

	vmovupd	(%r12,%rax), %ymm0
	vmovupd	32(%r12,%rax), %ymm1
	vmovupd	64(%r12,%rax), %ymm2
	vmovupd	96(%r12,%rax), %ymm3

	movq	%r11, %rdx
	testq	%rdx, %rdx
	jz	.L16s
	movq	%r13, %rbx			# A pointer (column i, row k)
	leaq	(%r14,%rax), %rbp		# B pointer (row k, column j)
.L16k:
	vbroadcastsd (%rbx), %ymm4
	vmulpd	(%rbp), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	32(%rbp), %ymm4, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	vmulpd	64(%rbp), %ymm4, %ymm7
	vaddpd	%ymm7, %ymm2, %ymm2
	vmulpd	96(%rbp), %ymm4, %ymm8
	vaddpd	%ymm8, %ymm3, %ymm3
	addq	%r10, %rbx
	addq	%r9,  %rbp
	decq	%rdx
	jnz	.L16k
.L16s:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm3, %ymm3
	vmovupd	%ymm0, (%r12,%rax)
	vmovupd	%ymm1, 32(%r12,%rax)
	vmovupd	%ymm2, 64(%r12,%rax)
	vmovupd	%ymm3, 96(%r12,%rax)

	addq	$128, %rax
	subq	$16, %r15
	jmp	.Lj16

#---------------------------- 8 doubles per step ---------------------------
.Lj8:
	cmpq	$8, %r15
	jl	.Lj4

	vmovupd	(%r12,%rax), %ymm0
	vmovupd	32(%r12,%rax), %ymm1

	movq	%r11, %rdx
	testq	%rdx, %rdx
	jz	.L8s
	movq	%r13, %rbx
	leaq	(%r14,%rax), %rbp
.L8k:
	vbroadcastsd (%rbx), %ymm4
	vmulpd	(%rbp), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	32(%rbp), %ymm4, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1
	addq	%r10, %rbx
	addq	%r9,  %rbp
	decq	%rdx
	jnz	.L8k
.L8s:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmovupd	%ymm0, (%r12,%rax)
	vmovupd	%ymm1, 32(%r12,%rax)

	addq	$64, %rax
	subq	$8, %r15

#---------------------------- 4 doubles per step ---------------------------
.Lj4:
	cmpq	$4, %r15
	jl	.Lj1

	vmovupd	(%r12,%rax), %ymm0

	movq	%r11, %rdx
	testq	%rdx, %rdx
	jz	.L4s
	movq	%r13, %rbx
	leaq	(%r14,%rax), %rbp
.L4k:
	vbroadcastsd (%rbx), %ymm4
	vmulpd	(%rbp), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	%r10, %rbx
	addq	%r9,  %rbp
	decq	%rdx
	jnz	.L4k
.L4s:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r12,%rax)

	addq	$32, %rax
	subq	$4, %r15

#---------------------------- scalar tail (0..3) ---------------------------
.Lj1:
	testq	%r15, %r15
	jz	.Ljdone

	vmovsd	(%r12,%rax), %xmm0

	movq	%r11, %rdx
	testq	%rdx, %rdx
	jz	.L1s
	movq	%r13, %rbx
	leaq	(%r14,%rax), %rbp
.L1k:
	vmovsd	(%rbx), %xmm4
	vmulsd	(%rbp), %xmm4, %xmm5
	vaddsd	%xmm5, %xmm0, %xmm0
	addq	%r10, %rbx
	addq	%r9,  %rbp
	decq	%rdx
	jnz	.L1k
.L1s:
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r12,%rax)

	addq	$8, %rax
	decq	%r15
	jmp	.Lj1

.Ljdone:
	addq	%r9,  %r12			# next row of B
	addq	%r9,  %r14
	addq	%r10, %r13			# next row of A ...
	addq	$8,   %r13			# ... and next column
	decq	%r11				# kcount--
	incq	%r8
	cmpq	%rdi, %r8
	jl	.Louter

.Lret:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
