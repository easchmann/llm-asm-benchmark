	.text
	.globl mvt
	.type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# System V: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A

mvt:
	# Save all callee-saved registers we will use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r10		# r10 = n
	testq	%r10, %r10
	jz	.Lret_n

	movq	%rsi, %r11		# r11 = x1
	movq	%rdx, %r12		# r12 = x2
	movq	%rcx, %r13		# r13 = y_1
	movq	%r8,  %r14		# r14 = y_2
	movq	%r9,  %r15		# r15 = A

	movq	%r10, %rax
	andq	$-4, %rax		# rax = n & ~3 (vector loop count)

	xorl	%ebx, %ebx		# rbx = i = 0

.Lrow_loop:
	cmpq	%r10, %rbx
	jge	.Lrow_done

	# row_ptr = A + i * n * 8
	movq	%rbx, %rax
	imulq	%r10, %rax
	leaq	(%r15, %rax, 8), %rcx	# rcx = &A[i][0]

	# y_2[i] broadcast to ymm
	leaq	(%r14, %rbx, 8), %r8
	vmovsd	(%r8), %xmm0
	vbroadcastsd %xmm0, %ymm1		# ymm1 = [y2i]*4

	# Zero dot product accumulator
	vxorpd	%ymm2, %ymm2, %ymm2

	xorl	%edx, %edx		# rdx = j = 0

.Lvec_loop:
	cmpq	%rax, %rdx
	jge	.Lvec_done

	leaq	(%rcx, %rdx, 8), %r8	# r8 = &A[i][j]
	leaq	(%r13, %rdx, 8), %r9	# r9 = &y_1[j]

	vmovupd	(%r8), %ymm3		# ymm3 = A[i][j..j+3]
	vmovupd	(%r9), %ymm4		# ymm4 = y_1[j..j+3]

	vmulpd	%ymm3, %ymm4, %ymm4	# ymm4 = A * y_1
	vaddpd	%ymm2, %ymm4, %ymm2	# ymm2 += A * y_1

	vmovupd	(%r8), %ymm5		# reload A[i][j..j+3]
	vmulpd	%ymm1, %ymm5, %ymm5	# ymm5 = A * y2i

	leaq	(%r12, %rdx, 8), %r13	# r13 = &x2[j]
	vmovupd	(%r13), %ymm6		# ymm6 = x2[j..j+3]
	vaddpd	%ymm5, %ymm6, %ymm6	# ymm6 = x2 + A*y2i
	vmovupd	%ymm6, (%r13)		# store back

	addq	$4, %rdx
	jmp	.Lvec_loop

.Lvec_done:
	# Reduce ymm2 [a,b,c,d] to scalar sum
	vextractf128 $1, %ymm2, %xmm1	# xmm1 = [c, d]
	vextractf128 $0, %ymm2, %xmm0	# xmm0 = [a, b]
	vaddpd	%xmm0, %xmm1, %xmm0	# xmm0 = [a+c, b+d]

	# Sum the two lanes
	vshufpd	$1, %xmm0, %xmm0, %xmm1	# xmm1 = [b+d, a+c]
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0[0] = total

	# x1[i] += total
	leaq	(%r11, %rbx, 8), %r13	# r13 = &x1[i]
	vmovsd	(%r13), %xmm2
	vaddsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13)

	# Scalar tail: j from (n & ~3) to n-1
	movq	%rax, %rdx		# rdx = start of tail

.Lscalar_loop:
	cmpq	%r10, %rdx
	jge	.Lscalar_done

	# A[i][j] = A + (i*n + j) * 8
	movq	%rbx, %rax
	imulq	%r10, %rax
	leaq	(%rax, %rdx), %rax	# rax = i*n + j
	leaq	(%r15, %rax, 8), %r8	# r8 = &A[i][j]

	leaq	(%r13, %rdx, 8), %r9	# r9 = &y_1[j]

	vmovsd	(%r8), %xmm0		# xmm0 = A[i][j]
	vmovsd	(%r9), %xmm1		# xmm1 = y_1[j]
	vmulsd	%xmm0, %xmm1, %xmm1	# xmm1 = A * y_1

	# x1[i] += A[i][j] * y_1[j]
	leaq	(%r11, %rbx, 8), %r13	# r13 = &x1[i]
	vmovsd	(%r13), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r13)

	# x2[j] += A[i][j] * y2i
	leaq	(%r14, %rbx, 8), %r9	# r9 = &y_2[i]
	vmovsd	(%r8), %xmm3		# xmm3 = A[i][j]
	vmovsd	(%r9), %xmm4		# xmm4 = y2i
	vmulsd	%xmm3, %xmm4, %xmm4	# xmm4 = A * y2i

	leaq	(%r12, %rdx, 8), %r13	# r13 = &x2[j]
	vmovsd	(%r13), %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, (%r13)

	addq	$1, %rdx
	jmp	.Lscalar_loop

.Lscalar_done:
	addq	$1, %rbx
	jmp	.Lrow_loop

.Lrow_done:
	vzeroupper

.Lret_n:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size mvt, .-mvt
