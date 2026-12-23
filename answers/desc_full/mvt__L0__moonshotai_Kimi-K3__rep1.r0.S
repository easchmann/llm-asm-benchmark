	.text
	.globl	mvt
	.type	mvt, @function
# void mvt(long n, double *x1, double *x2,
#          const double *y_1, const double *y_2, const double *A)
#   rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
mvt:
	pushq	%rbx

	# ---------------------------------------------------------------
	# Loop 1:  x1[i] += sum_j A[i*n + j] * y_1[j]
	# Inner reduction j is vectorized 8-wide (2 x ymm accumulators).
	# ---------------------------------------------------------------
	movq	%rdi, %rbx
	andq	$-8, %rbx		# rbx = n rounded down to multiple of 8
	xorl	%r10d, %r10d		# r10 = i
	movq	%r9, %r11		# r11 = &A[i*n]
.L1_outer:
	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator lanes 0-3
	vxorpd	%ymm1, %ymm1, %ymm1	# accumulator lanes 4-7
	xorl	%eax, %eax		# rax = j
	cmpq	%rbx, %rax
	jae	.L1_reduce
.L1_vec:
	vmovupd	(%r11,%rax,8), %ymm2
	vmulpd	(%rcx,%rax,8), %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmovupd	32(%r11,%rax,8), %ymm3
	vmulpd	32(%rcx,%rax,8), %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	addq	$8, %rax
	cmpq	%rbx, %rax
	jb	.L1_vec
.L1_reduce:
	# horizontal sum of (ymm0 + ymm1) into scalar xmm0
	vaddpd	%ymm1, %ymm0, %ymm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	# scalar remainder over j
	cmpq	%rdi, %rax
	jae	.L1_done
.L1_tail:
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	(%rcx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.L1_tail
.L1_done:
	vaddsd	(%rsi,%r10,8), %xmm0, %xmm0	# x1[i] += sum
	vmovsd	%xmm0, (%rsi,%r10,8)
	addq	$1, %r10
	leaq	(%r11,%rdi,8), %r11	# next row of A
	cmpq	%rdi, %r10
	jb	.L1_outer

	# ---------------------------------------------------------------
	# Loop 2:  x2[i] += sum_j A[j*n + i] * y_2[j]
	# Interchanged: for each j, broadcast y_2[j] and vectorize over i
	# (keeps the same per-element accumulation order as the C code).
	# ---------------------------------------------------------------
	movq	%rdi, %rbx
	andq	$-4, %rbx		# rbx = n rounded down to multiple of 4
	xorl	%r10d, %r10d		# r10 = j
	movq	%r9, %r11		# r11 = &A[j*n]
.L2_outer:
	vbroadcastsd (%r8,%r10,8), %ymm0	# ymm0 = y_2[j] in all lanes
	xorl	%eax, %eax		# rax = i
	cmpq	%rbx, %rax
	jae	.L2_tail_entry
.L2_vec:
	vmovupd	(%r11,%rax,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	(%rdx,%rax,8), %ymm1, %ymm1
	vmovupd	%ymm1, (%rdx,%rax,8)	# x2[i..i+3] += A[j*n+i..] * y_2[j]
	addq	$4, %rax
	cmpq	%rbx, %rax
	jb	.L2_vec
.L2_tail_entry:
	cmpq	%rdi, %rax
	jae	.L2_next
.L2_tail:
	vmovsd	(%r11,%rax,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%rdx,%rax,8), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%rax,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.L2_tail
.L2_next:
	addq	$1, %r10
	leaq	(%r11,%rdi,8), %r11	# next row of A
	cmpq	%rdi, %r10
	jb	.L2_outer

	vzeroupper
	popq	%rbx
	ret
	.size	mvt, .-mvt
	.section .note.GNU-stack,"",@progbits
