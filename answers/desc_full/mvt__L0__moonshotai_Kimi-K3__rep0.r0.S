	.text
	.globl	mvt
	.type	mvt, @function

# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
# System V: rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
#
# Note: the x2 loop is rewritten as "for each row j: x2(:) += A(j,:) * y_2(j)".
# Since no arrays overlap and each x2[i] still accumulates in j-order,
# this is bitwise identical to the original columnwise formulation.

mvt:
	pushq	%rbx
	testq	%rdi, %rdi
	jle	.Lret

	movq	%rdi, %rbx
	andq	$-8, %rbx		# rbx = n rounded down to multiple of 8

# ------------------------------------------------------------------
# x1[i] += sum_j A[i*n+j] * y_1[j]   (dot product of row i with y_1)
# ------------------------------------------------------------------
	xorq	%r10, %r10		# i = 0
	movq	%r9, %r11		# r11 = &A[i*n]
.Lx1_i:
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	xorq	%rax, %rax		# j = 0
	testq	%rbx, %rbx
	je	.Lx1_tail
.Lx1_vec:
	vmovupd	(%r11,%rax,8), %ymm2
	vmovupd	32(%r11,%rax,8), %ymm3
	vmulpd	(%rcx,%rax,8), %ymm2, %ymm2
	vmulpd	32(%rcx,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$8, %rax
	cmpq	%rbx, %rax
	jb	.Lx1_vec
	# horizontal reduction of the two accumulators
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm2
	vaddpd	%xmm2, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
.Lx1_tail:
	cmpq	%rdi, %rax
	jge	.Lx1_store
	vmovsd	(%r11,%rax,8), %xmm2
	vmulsd	(%rcx,%rax,8), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	addq	$1, %rax
	jmp	.Lx1_tail
.Lx1_store:
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%rsi,%r10,8)
	addq	$1, %r10
	leaq	(%r11,%rdi,8), %r11	# next row of A
	cmpq	%rdi, %r10
	jb	.Lx1_i

# ------------------------------------------------------------------
# x2[i] += sum_j A[j*n+i] * y_2[j]
# done as: for each j, x2(:) += A(j,:) * y_2(j)
# ------------------------------------------------------------------
	xorq	%r10, %r10		# j = 0
	movq	%r9, %r11		# r11 = &A[j*n]
.Lx2_j:
	vbroadcastsd (%r8,%r10,8), %ymm0	# ymm0 = y_2[j] in all lanes
	xorq	%rax, %rax		# i = 0
	testq	%rbx, %rbx
	je	.Lx2_tail
.Lx2_vec:
	vmovupd	(%r11,%rax,8), %ymm1
	vmovupd	32(%r11,%rax,8), %ymm2
	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	(%rdx,%rax,8), %ymm1, %ymm1
	vaddpd	32(%rdx,%rax,8), %ymm2, %ymm2
	vmovupd	%ymm1, (%rdx,%rax,8)
	vmovupd	%ymm2, 32(%rdx,%rax,8)
	addq	$8, %rax
	cmpq	%rbx, %rax
	jb	.Lx2_vec
.Lx2_tail:
	cmpq	%rdi, %rax
	jge	.Lx2_next
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1	# low lane of ymm0 holds y_2[j]
	vaddsd	(%rdx,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rax,8)
	addq	$1, %rax
	jmp	.Lx2_tail
.Lx2_next:
	addq	$1, %r10
	leaq	(%r11,%rdi,8), %r11	# next row of A
	cmpq	%rdi, %r10
	jb	.Lx2_j

.Lret:
	vzeroupper
	popq	%rbx
	ret
	.size	mvt, .-mvt

	.section .note.GNU-stack,"",@progbits
