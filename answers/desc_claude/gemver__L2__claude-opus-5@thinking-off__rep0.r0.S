	.text
	.globl	gemver
	.type	gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
#   rdi  = n          xmm0 = alpha      xmm1 = beta
#   rsi  = A          rdx  = u1         rcx  = v1
#   r8   = u2         r9   = v2
#   16(%rbp) = w   24(%rbp) = x   32(%rbp) = y   40(%rbp) = z
#
# Steps (in order, each using the previous results):
#   1)  A = A + u1*v1^T + u2*v2^T
#   2)  x = x + beta*A^T*y + z
#   3)  w = w + alpha*A*x
#
# Local frame (relative to %rbp):
#    -8  v2
#   -16  row stride in bytes (8*n)
#   -24  A base
#   -32  u1
#   -40  v1
#   -48  u2
#
# Uses SSE2/AVX/AVX2 only (no FMA, no AVX-512).

gemver:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$64, %rsp

	mov	16(%rbp), %r14		# w
	mov	24(%rbp), %r15		# x
	mov	32(%rbp), %r12		# y
	mov	40(%rbp), %r13		# z

	test	%rdi, %rdi
	jle	.Ldone

	mov	%rdi, %rbx		# n
	mov	%r9,  -8(%rbp)		# v2
	mov	%rdi, %rax
	shl	$3, %rax
	mov	%rax, -16(%rbp)		# 8*n  (row stride)
	mov	%rsi, -24(%rbp)		# A
	mov	%rdx, -32(%rbp)		# u1
	mov	%rcx, -40(%rbp)		# v1
	mov	%r8,  -48(%rbp)		# u2

	vbroadcastsd	%xmm0, %ymm14	# alpha in all lanes
	vbroadcastsd	%xmm1, %ymm15	# beta  in all lanes

#==============================================================
# Step 1:  A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
#==============================================================
	mov	-24(%rbp), %r11		# row pointer
	xor	%r10, %r10		# i = 0

	.p2align 4
.L1_row:
	mov	-32(%rbp), %rax
	vbroadcastsd	(%rax,%r10,8), %ymm0	# u1[i]
	mov	-48(%rbp), %rax
	vbroadcastsd	(%rax,%r10,8), %ymm1	# u2[i]
	mov	-40(%rbp), %rsi		# v1
	mov	-8(%rbp),  %rdi		# v2

	xor	%rax, %rax		# j = 0
	mov	%rbx, %rcx
	and	$-4, %rcx		# n & ~3
	jz	.L1_tail

	.p2align 4
.L1_j4:
	vmovupd	(%rsi,%rax,8), %ymm2
	vmovupd	(%rdi,%rax,8), %ymm3
	vmovupd	(%r11,%rax,8), %ymm4
	vmulpd	%ymm0, %ymm2, %ymm2
	vmulpd	%ymm1, %ymm3, %ymm3
	vaddpd	%ymm2, %ymm4, %ymm4
	vaddpd	%ymm3, %ymm4, %ymm4
	vmovupd	%ymm4, (%r11,%rax,8)
	add	$4, %rax
	cmp	%rcx, %rax
	jb	.L1_j4

.L1_tail:
	cmp	%rbx, %rax
	jae	.L1_row_done
	.p2align 4
.L1_j1:
	vmovsd	(%rsi,%rax,8), %xmm2
	vmovsd	(%rdi,%rax,8), %xmm3
	vmovsd	(%r11,%rax,8), %xmm4
	vmulsd	%xmm0, %xmm2, %xmm2
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	%xmm2, %xmm4, %xmm4
	vaddsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, (%r11,%rax,8)
	add	$1, %rax
	cmp	%rbx, %rax
	jb	.L1_j1

.L1_row_done:
	add	-16(%rbp), %r11
	add	$1, %r10
	cmp	%rbx, %r10
	jb	.L1_row

#==============================================================
# Step 2:  x = x + beta*A^T*y + z
#   pass A: for each row i:  x[j] += (beta*y[i]) * A[i][j]
#   then:                    x[j] += z[j]
#==============================================================
	mov	-24(%rbp), %r11		# row pointer
	xor	%r10, %r10		# i = 0

	.p2align 4
.L2_row:
	vbroadcastsd	(%r12,%r10,8), %ymm0	# y[i]
	vmulpd	%ymm15, %ymm0, %ymm0		# beta*y[i]

	xor	%rax, %rax		# j = 0
	mov	%rbx, %rcx
	and	$-4, %rcx
	jz	.L2_tail

	.p2align 4
.L2_j4:
	vmovupd	(%r11,%rax,8), %ymm2	# A[i][j..j+3]
	vmovupd	(%r15,%rax,8), %ymm3	# x[j..j+3]
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r15,%rax,8)
	add	$4, %rax
	cmp	%rcx, %rax
	jb	.L2_j4

.L2_tail:
	cmp	%rbx, %rax
	jae	.L2_row_done
	.p2align 4
.L2_j1:
	vmovsd	(%r11,%rax,8), %xmm2
	vmovsd	(%r15,%rax,8), %xmm3
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r15,%rax,8)
	add	$1, %rax
	cmp	%rbx, %rax
	jb	.L2_j1

.L2_row_done:
	add	-16(%rbp), %r11
	add	$1, %r10
	cmp	%rbx, %r10
	jb	.L2_row

	# x += z
	xor	%rax, %rax
	mov	%rbx, %rcx
	and	$-4, %rcx
	jz	.L2z_tail

	.p2align 4
.L2z_4:
	vmovupd	(%r15,%rax,8), %ymm0
	vmovupd	(%r13,%rax,8), %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	vmovupd	%ymm0, (%r15,%rax,8)
	add	$4, %rax
	cmp	%rcx, %rax
	jb	.L2z_4

.L2z_tail:
	cmp	%rbx, %rax
	jae	.L3_start
	.p2align 4
.L2z_1:
	vmovsd	(%r15,%rax,8), %xmm0
	vmovsd	(%r13,%rax,8), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%rax,8)
	add	$1, %rax
	cmp	%rbx, %rax
	jb	.L2z_1

#==============================================================
# Step 3:  w[i] += alpha * sum_j A[i][j]*x[j]
#==============================================================
.L3_start:
	mov	-24(%rbp), %r11		# row pointer
	xor	%r10, %r10		# i = 0

	.p2align 4
.L3_row:
	vxorpd	%ymm0, %ymm0, %ymm0	# acc0
	vxorpd	%ymm1, %ymm1, %ymm1	# acc1

	xor	%rax, %rax		# j = 0
	mov	%rbx, %rcx
	and	$-8, %rcx		# n & ~7
	jz	.L3_fold

	.p2align 4
.L3_j8:
	vmovupd	  (%r11,%rax,8), %ymm2
	vmovupd	32(%r11,%rax,8), %ymm3
	vmulpd	  (%r15,%rax,8), %ymm2, %ymm2
	vmulpd	32(%r15,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1
	add	$8, %rax
	cmp	%rcx, %rax
	jb	.L3_j8

.L3_fold:
	vaddpd	%ymm1, %ymm0, %ymm0
	mov	%rbx, %rcx
	and	$-4, %rcx
	cmp	%rcx, %rax
	jae	.L3_reduce

	.p2align 4
.L3_j4:
	vmovupd	(%r11,%rax,8), %ymm2
	vmulpd	(%r15,%rax,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	add	$4, %rax
	cmp	%rcx, %rax
	jb	.L3_j4

.L3_reduce:
	vextractf128	$1, %ymm0, %xmm2
	vaddpd		%xmm2, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm2
	vaddsd		%xmm2, %xmm0, %xmm0

	cmp	%rbx, %rax
	jae	.L3_finish
	.p2align 4
.L3_j1:
	vmovsd	(%r11,%rax,8), %xmm2
	vmulsd	(%r15,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	add	$1, %rax
	cmp	%rbx, %rax
	jb	.L3_j1

.L3_finish:
	vmulsd	%xmm14, %xmm0, %xmm0		# alpha * dot
	vaddsd	(%r14,%r10,8), %xmm0, %xmm0	# + w[i]
	vmovsd	%xmm0, (%r14,%r10,8)

	add	-16(%rbp), %r11
	add	$1, %r10
	cmp	%rbx, %r10
	jb	.L3_row

.Ldone:
	vzeroupper
	add	$64, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	gemver, .-gemver
	.section	.note.GNU-stack,"",@progbits
