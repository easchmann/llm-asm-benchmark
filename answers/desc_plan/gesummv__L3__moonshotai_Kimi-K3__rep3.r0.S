	.text
	.globl	gesummv
	.type	gesummv, @function

# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y)
#
# SysV AMD64 argument registers:
#   rdi = n, xmm0 = alpha, xmm1 = beta,
#   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
#
# Register use:
#   rax = row pointer into A (A + 8*n*i)
#   r10 = row pointer into B (B + 8*n*i)
#   rdx = row stride in bytes = 8*n
#   rsi = outer loop index i
#   rcx = inner loop index j
#   r11 = nvec = n & -4
#   ymm4 = accumulator for A-row dot x
#   ymm5 = accumulator for B-row dot x
#   ymm3 = shared x chunk, ymm2/ymm6 = scratch
#   (tmp deliberately unused; only caller-saved regs, no stack frame)

gesummv:
	movq	%rsi, %rax		# rax = A
	movq	%rdx, %r10		# r10 = B
	leaq	(,%rdi,8), %rdx		# rdx = 8*n (row stride in bytes)
	movq	%rdi, %r11
	andq	$-4, %r11		# r11 = n rounded down to multiple of 4
	xorl	%esi, %esi		# i = 0

.Lrow_loop:
	xorl	%ecx, %ecx		# j = 0
	vxorpd	%ymm4, %ymm4, %ymm4	# dotA = 0
	vxorpd	%ymm5, %ymm5, %ymm5	# dotB = 0

	# Vector inner loop: 4 doubles per iteration, j < nvec
	jmp	.Lvec_check
.Lvec_loop:
	vmovupd	(%r8,%rcx,8), %ymm3	# x[j..j+3]
	vmovupd	(%rax,%rcx,8), %ymm2	# A[i][j..j+3]
	vmulpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	vmovupd	(%r10,%rcx,8), %ymm6	# B[i][j..j+3]
	vmulpd	%ymm3, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	addq	$4, %rcx
.Lvec_check:
	cmpq	%r11, %rcx
	jb	.Lvec_loop

	# Horizontal reduction of ymm4 -> scalar dotA in low lane of xmm4
	vextractf128	$1, %ymm4, %xmm2
	vaddpd	%xmm2, %xmm4, %xmm4
	vunpckhpd	%xmm4, %xmm4, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4

	# Horizontal reduction of ymm5 -> scalar dotB in low lane of xmm5
	vextractf128	$1, %ymm5, %xmm6
	vaddpd	%xmm6, %xmm5, %xmm5
	vunpckhpd	%xmm5, %xmm5, %xmm2
	vaddsd	%xmm2, %xmm5, %xmm5

	# Scalar tail loop: handles the remaining n mod 4 elements
	jmp	.Ltail_check
.Ltail_loop:
	vmovsd	(%r8,%rcx,8), %xmm3	# x[j]
	vmovsd	(%rax,%rcx,8), %xmm2	# A[i][j]
	vmulsd	%xmm3, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm4, %xmm4
	vmovsd	(%r10,%rcx,8), %xmm6	# B[i][j]
	vmulsd	%xmm3, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	incq	%rcx
.Ltail_check:
	cmpq	%rdi, %rcx
	jb	.Ltail_loop

	# y[i] = alpha*dotA + beta*dotB
	vmulsd	%xmm0, %xmm4, %xmm4
	vmulsd	%xmm1, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, (%r9,%rsi,8)

	# Advance to next row
	addq	%rdx, %rax
	addq	%rdx, %r10
	incq	%rsi
	cmpq	%rdi, %rsi
	jb	.Lrow_loop

	vzeroupper
	ret

	.size	gesummv, .-gesummv

	.section .note.GNU-stack,"",@progbits
