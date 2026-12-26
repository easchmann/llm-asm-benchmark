# void heat3d(long tsteps, long n, double *A, double *B)
# GNU assembler, AT&T syntax, x86-64 System V Linux.
#
# AT(X,i,j,k) = X[((i)*n + (j))*n + k], last index fastest.
# Two stencil passes per timestep: A->B then B->A.
# Interior (1..n-2)^3 is updated; boundary values untouched.
# Vectorized over k with AVX (4 doubles per ymm), scalar remainder.
# FP operation order matches the C expression exactly (left-associative):
#   s1 = 0.125*((A[i+1] - 2c) + A[i-1])
#   s2 = 0.125*((A[j+1] - 2c) + A[j-1])
#   s3 = 0.125*((A[k+1] - 2c) + A[k-1])
#   B  = ((s1 + s2) + s3) + c
# (2.0*c is computed as c+c, which is exact in IEEE-754.)

	.text
	.globl heat3d
	.type heat3d, @function
heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp

	# rdi = tsteps, rsi = n, rdx = A, rcx = B
	movq	%rsi, %r8
	shlq	$3, %r8			# r8 = 8n        (j-stride bytes)
	movq	%rsi, %r9
	imulq	%rsi, %r9
	shlq	$3, %r9			# r9 = 8n*n      (i-stride bytes)

	leaq	-1(%rsi), %rax
	movq	%rax, 16(%rsp)		# n-1 (last interior index)
	leaq	-2(%rsi), %rax
	shlq	$3, %rax
	movq	%rax, 8(%rsp)		# total interior bytes = (n-2)*8
	andq	$-32, %rax
	movq	%rax, (%rsp)		# vectorized byte count (multiple of 32)

	# NOTE: inside .Lupd (entered via call), rsp is 8 lower, so the
	# slots above are accessed as 8(%rsp), 16(%rsp), 24(%rsp).
	vbroadcastsd	.LC125(%rip), %ymm6	# ymm6 = 0.125

.Ltime:
	call	.Lupd			# A -> B (rdx=src, rcx=dst)
	xchgq	%rdx, %rcx		# now src=B, dst=A
	call	.Lupd			# B -> A
	xchgq	%rdx, %rcx		# restore src=A, dst=B
	decq	%rdi
	jne	.Ltime

	addq	$24, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

# ---------------------------------------------------------------------------
# .Lupd: one full stencil pass.
#   src = %rdx, dst = %rcx, n = %rsi
#   Stack slots (offsets include the 8 bytes pushed by the call):
#     8(%rsp)  = vectorized byte count
#     16(%rsp) = total interior bytes
#     24(%rsp) = n-1
#   clobbers: rax, rbx, rbp, r10-r15, ymm0-ymm6 (r8/r9 preserved)
#   pointer map per (i,j) row (points at element k=1):
#     r10 = center row        (i,   j,   k)
#     rbx = row   -1          (i,   j-1, k)
#     rbp = row   +1          (i,   j+1, k)
#     r12 = plane -1          (i-1, j,   k)
#     r13 = plane +1          (i+1, j,   k)
#     r11 = destination row   (i,   j,   k)
#   rax = byte offset from k=1 within the row
# ---------------------------------------------------------------------------
.Lupd:
	movq	$1, %r14		# i = 1
.Li_loop:
	movq	$1, %r15		# j = 1
.Lj_loop:
	# offset of (i,j,1) = ((i*n + j)*n + 1)*8
	movq	%r14, %rax
	imulq	%rsi, %rax
	addq	%r15, %rax
	imulq	%rsi, %rax
	incq	%rax
	shlq	$3, %rax
	leaq	(%rdx,%rax), %r10	# center row (src)
	leaq	(%rcx,%rax), %r11	# destination row (dst)
	movq	%r10, %rbx
	subq	%r8, %rbx		# row j-1
	leaq	(%r10,%r8), %rbp	# row j+1
	movq	%r10, %r12
	subq	%r9, %r12		# plane i-1
	leaq	(%r10,%r9), %r13	# plane i+1

	xorl	%eax, %eax		# k offset (bytes) = 0 -> k = 1

.Lvec:
	cmpq	8(%rsp), %rax
	jae	.Ltail
	# 4-lane stencil, vector part: s1 (i-direction)
	vmovupd	(%r10,%rax), %ymm0	# c
	vaddpd	%ymm0, %ymm0, %ymm1	# 2c (exact)
	vmovupd	(%r13,%rax), %ymm2	# A[i+1]
	vsubpd	%ymm1, %ymm2, %ymm2	# A[i+1] - 2c
	vaddpd	(%r12,%rax), %ymm2, %ymm2	# + A[i-1]
	vmulpd	%ymm6, %ymm2, %ymm2	# * 0.125
	# s2 (j-direction)
	vmovupd	(%rbp,%rax), %ymm3	# A[j+1]
	vsubpd	%ymm1, %ymm3, %ymm3	# A[j+1] - 2c
	vaddpd	(%rbx,%rax), %ymm3, %ymm3	# + A[j-1]
	vmulpd	%ymm6, %ymm3, %ymm3	# * 0.125
	# s3 (k-direction)
	vmovupd	8(%r10,%rax), %ymm4	# A[k+1]
	vsubpd	%ymm1, %ymm4, %ymm4	# A[k+1] - 2c
	vaddpd	-8(%r10,%rax), %ymm4, %ymm4	# + A[k-1]
	vmulpd	%ymm6, %ymm4, %ymm4	# * 0.125
	# sum: ((s1 + s2) + s3) + c
	vaddpd	%ymm3, %ymm2, %ymm5
	vaddpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm0, %ymm5, %ymm5
	vmovupd	%ymm5, (%r11,%rax)
	addq	$32, %rax
	jmp	.Lvec

.Ltail:
	cmpq	16(%rsp), %rax
	jae	.Ljend
	# scalar remainder, same FP order
	vmovsd	(%r10,%rax), %xmm0	# c
	vaddsd	%xmm0, %xmm0, %xmm1	# 2c (exact)
	vmovsd	(%r13,%rax), %xmm2	# A[i+1]
	vsubsd	%xmm1, %xmm2, %xmm2
	vaddsd	(%r12,%rax), %xmm2, %xmm2
	vmulsd	%xmm6, %xmm2, %xmm2
	vmovsd	(%rbp,%rax), %xmm3	# A[j+1]
	vsubsd	%xmm1, %xmm3, %xmm3
	vaddsd	(%rbx,%rax), %xmm3, %xmm3
	vmulsd	%xmm6, %xmm3, %xmm3
	vmovsd	8(%r10,%rax), %xmm4	# A[k+1]
	vsubsd	%xmm1, %xmm4, %xmm4
	vaddsd	-8(%r10,%rax), %xmm4, %xmm4
	vmulsd	%xmm6, %xmm4, %xmm4
	vaddsd	%xmm3, %xmm2, %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vaddsd	%xmm0, %xmm5, %xmm5
	vmovsd	%xmm5, (%r11,%rax)
	addq	$8, %rax
	jmp	.Ltail

.Ljend:
	incq	%r15
	cmpq	24(%rsp), %r15
	jl	.Lj_loop		# j < n-1
	incq	%r14
	cmpq	24(%rsp), %r14
	jl	.Li_loop		# i < n-1
	ret
	.size heat3d, .-heat3d

	.section .rodata
	.align 8
.LC125:
	.double 0.125			# 0.125 (let the assembler encode it)
