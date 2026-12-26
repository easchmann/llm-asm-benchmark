	.text
	.globl	trmm
	.type	trmm, @function

# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi = m
#   rsi = n
#   xmm0 = alpha
#   rdx = A
#   rcx = B

trmm:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	test	%rdi, %rdi
	jle	.Ldone
	test	%rsi, %rsi
	jle	.Ldone

	# broadcast alpha into ymm15
	vbroadcastsd	%xmm0, %ymm15

	mov	%rdi, %r8		# r8 = m
	mov	%rsi, %r9		# r9 = n
	mov	%rdx, %r10		# r10 = A
	mov	%rcx, %r11		# r11 = B

	lea	0(,%r9,8), %r12		# r12 = n*8 = row stride of B in bytes
	lea	0(,%r8,8), %r13		# r13 = m*8 = row stride of A in bytes

	xor	%r14, %r14		# r14 = i = 0
	mov	%r11, %r15		# r15 = &B[i][0]

.Lrow_loop:
	# ---- Phase 1: accumulate B[i][:] += A[k][i] * B[k][:] for k = i+1 .. m-1
	lea	1(%r14), %rax		# rax = k = i+1
	cmp	%r8, %rax
	jge	.Lscale

	# rbx = &A[k][i] = A + k*m*8 + i*8
	mov	%rax, %rbx
	imul	%r13, %rbx
	lea	(%r10,%rbx), %rbx
	lea	(%rbx,%r14,8), %rbx

	# rcx = &B[k][0] = B[i][0] + (k-i)*rowstride = r15 + rowstride
	lea	(%r15,%r12), %rcx

.Lk_loop:
	vbroadcastsd	(%rbx), %ymm14	# a = A[k][i]

	xor	%rdx, %rdx		# j = 0
	mov	%r9, %rdi
	and	$-16, %rdi		# multiple of 16
	jz	.Lk_tail8_chk

.Lk_v16:
	vmovupd	(%r15,%rdx,8), %ymm0
	vmovupd	32(%r15,%rdx,8), %ymm1
	vmovupd	64(%r15,%rdx,8), %ymm2
	vmovupd	96(%r15,%rdx,8), %ymm3
	vmovupd	(%rcx,%rdx,8), %ymm4
	vmovupd	32(%rcx,%rdx,8), %ymm5
	vmovupd	64(%rcx,%rdx,8), %ymm6
	vmovupd	96(%rcx,%rdx,8), %ymm7
	vfmadd231pd	%ymm14, %ymm4, %ymm0
	vfmadd231pd	%ymm14, %ymm5, %ymm1
	vfmadd231pd	%ymm14, %ymm6, %ymm2
	vfmadd231pd	%ymm14, %ymm7, %ymm3
	vmovupd	%ymm0, (%r15,%rdx,8)
	vmovupd	%ymm1, 32(%r15,%rdx,8)
	vmovupd	%ymm2, 64(%r15,%rdx,8)
	vmovupd	%ymm3, 96(%r15,%rdx,8)
	add	$16, %rdx
	cmp	%rdi, %rdx
	jb	.Lk_v16

.Lk_tail8_chk:
	lea	8(%rdx), %rdi
	cmp	%r9, %rdi
	ja	.Lk_tail4_chk
	vmovupd	(%r15,%rdx,8), %ymm0
	vmovupd	32(%r15,%rdx,8), %ymm1
	vmovupd	(%rcx,%rdx,8), %ymm4
	vmovupd	32(%rcx,%rdx,8), %ymm5
	vfmadd231pd	%ymm14, %ymm4, %ymm0
	vfmadd231pd	%ymm14, %ymm5, %ymm1
	vmovupd	%ymm0, (%r15,%rdx,8)
	vmovupd	%ymm1, 32(%r15,%rdx,8)
	add	$8, %rdx

.Lk_tail4_chk:
	lea	4(%rdx), %rdi
	cmp	%r9, %rdi
	ja	.Lk_tail2_chk
	vmovupd	(%r15,%rdx,8), %ymm0
	vmovupd	(%rcx,%rdx,8), %ymm4
	vfmadd231pd	%ymm14, %ymm4, %ymm0
	vmovupd	%ymm0, (%r15,%rdx,8)
	add	$4, %rdx

.Lk_tail2_chk:
	lea	2(%rdx), %rdi
	cmp	%r9, %rdi
	ja	.Lk_tail1_chk
	vmovupd	(%r15,%rdx,8), %xmm0
	vmovupd	(%rcx,%rdx,8), %xmm4
	vfmadd231pd	%xmm14, %xmm4, %xmm0
	vmovupd	%xmm0, (%r15,%rdx,8)
	add	$2, %rdx

.Lk_tail1_chk:
	cmp	%r9, %rdx
	jae	.Lk_next
	vmovsd	(%r15,%rdx,8), %xmm0
	vmovsd	(%rcx,%rdx,8), %xmm4
	vfmadd231sd	%xmm14, %xmm4, %xmm0
	vmovsd	%xmm0, (%r15,%rdx,8)

.Lk_next:
	add	%r13, %rbx		# &A[k+1][i]
	add	%r12, %rcx		# &B[k+1][0]
	add	$1, %rax
	cmp	%r8, %rax
	jb	.Lk_loop

	# ---- Phase 2: B[i][:] *= alpha
.Lscale:
	xor	%rdx, %rdx
	mov	%r9, %rdi
	and	$-16, %rdi
	jz	.Ls_tail8_chk

.Ls_v16:
	vmovupd	(%r15,%rdx,8), %ymm0
	vmovupd	32(%r15,%rdx,8), %ymm1
	vmovupd	64(%r15,%rdx,8), %ymm2
	vmovupd	96(%r15,%rdx,8), %ymm3
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmulpd	%ymm15, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm3, %ymm3
	vmovupd	%ymm0, (%r15,%rdx,8)
	vmovupd	%ymm1, 32(%r15,%rdx,8)
	vmovupd	%ymm2, 64(%r15,%rdx,8)
	vmovupd	%ymm3, 96(%r15,%rdx,8)
	add	$16, %rdx
	cmp	%rdi, %rdx
	jb	.Ls_v16

.Ls_tail8_chk:
	lea	8(%rdx), %rdi
	cmp	%r9, %rdi
	ja	.Ls_tail4_chk
	vmovupd	(%r15,%rdx,8), %ymm0
	vmovupd	32(%r15,%rdx,8), %ymm1
	vmulpd	%ymm15, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm1, %ymm1
	vmovupd	%ymm0, (%r15,%rdx,8)
	vmovupd	%ymm1, 32(%r15,%rdx,8)
	add	$8, %rdx

.Ls_tail4_chk:
	lea	4(%rdx), %rdi
	cmp	%r9, %rdi
	ja	.Ls_tail2_chk
	vmovupd	(%r15,%rdx,8), %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r15,%rdx,8)
	add	$4, %rdx

.Ls_tail2_chk:
	lea	2(%rdx), %rdi
	cmp	%r9, %rdi
	ja	.Ls_tail1_chk
	vmovupd	(%r15,%rdx,8), %xmm0
	vmulpd	%xmm15, %xmm0, %xmm0
	vmovupd	%xmm0, (%r15,%rdx,8)
	add	$2, %rdx

.Ls_tail1_chk:
	cmp	%r9, %rdx
	jae	.Lrow_next
	vmovsd	(%r15,%rdx,8), %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%rdx,8)

.Lrow_next:
	add	%r12, %r15		# &B[i+1][0]
	add	$1, %r14
	cmp	%r8, %r14
	jb	.Lrow_loop

	vzeroupper
.Ldone:
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
