	.text
	.globl	gesummv
	.type	gesummv, @function
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#   rdi = n, xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
gesummv:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	leaq	0(,%rdi,8), %rax	# rax = 8*n = row stride in bytes
	movq	%rdi, %r12
	andq	$-4, %r12		# r12 = n & -4: bound for vector part of j
	movq	%rsi, %r13		# r13 = &A[i][0], advanced per row
	movq	%rdx, %r14		# r14 = &B[i][0], advanced per row
	xorl	%ebx, %ebx		# i = 0

.Louter:
	vxorpd	%ymm2, %ymm2, %ymm2	# 4-lane accumulator for tmp row
	vxorpd	%ymm3, %ymm3, %ymm3	# 4-lane accumulator for y row
	xorl	%r11d, %r11d		# j = 0

	# vectorized inner loop: process x[j..j+3], A[i][j..j+3], B[i][j..j+3]
.Lvec:
	cmpq	%r12, %r11
	jae	.Lvec_done
	vmovupd	(%r8,%r11,8), %ymm4	# x[j..j+3]
	vmovupd	(%r13,%r11,8), %ymm5	# A[i][j..j+3]
	vmulpd	%ymm4, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmovupd	(%r14,%r11,8), %ymm6	# B[i][j..j+3]
	vmulpd	%ymm4, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3
	addq	$4, %r11
	jmp	.Lvec
.Lvec_done:

	# horizontal sum of ymm2 -> low double of xmm7 (sA)
	vextractf128	$1, %ymm2, %xmm7
	vaddpd	%xmm2, %xmm7, %xmm7	# lane0+lane2, lane1+lane3
	vunpckhpd	%xmm7, %xmm7, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7

	# horizontal sum of ymm3 -> low double of xmm9 (sB)
	vextractf128	$1, %ymm3, %xmm9
	vaddpd	%xmm3, %xmm9, %xmm9
	vunpckhpd	%xmm9, %xmm9, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9

	# scalar tail: remaining n mod 4 columns (0..3 iterations)
.Ltail:
	cmpq	%rdi, %r11
	jae	.Ltail_done
	vmovsd	(%r13,%r11,8), %xmm5
	vmulsd	(%r8,%r11,8), %xmm5, %xmm5	# A[i][j]*x[j]
	vaddsd	%xmm5, %xmm7, %xmm7
	vmovsd	(%r14,%r11,8), %xmm6
	vmulsd	(%r8,%r11,8), %xmm6, %xmm6	# B[i][j]*x[j]
	vaddsd	%xmm6, %xmm9, %xmm9
	incq	%r11
	jmp	.Ltail
.Ltail_done:

	# tmp[i] = sA ; y[i] = alpha*sA + beta*sB  (separate rounding, no FMA)
	vmovsd	%xmm7, (%rcx,%rbx,8)
	vmulsd	%xmm7, %xmm0, %xmm13	# alpha * sA
	vmulsd	%xmm9, %xmm1, %xmm14	# beta * sB
	vaddsd	%xmm14, %xmm13, %xmm13
	vmovsd	%xmm13, (%r9,%rbx,8)

	incq	%rbx
	addq	%rax, %r13		# advance to next row of A
	addq	%rax, %r14		# advance to next row of B
	cmpq	%rdi, %rbx
	jb	.Louter

	vzeroupper
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	gesummv, .-gesummv

	.section	.note.GNU-stack,"",@progbits
