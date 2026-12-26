	.text
	.globl	heat3d
	.type	heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Register map after setup:
#   rdi = remaining passes (2*tsteps), rdx = src base, rcx = dst base
#   r8  = nk = n-2, r9 = SJ = 8*n, r10 = SI = 8*n*n
#   r11 = -SJ, rbx = -SI
#   rbp = running src pointer, r15 = running dst pointer
#   r12 = i counter, r13 = j counter, r14 = nk>>2 (vector iters/row)
#   rax = vector loop counter, rsi = scalar remainder counter
#   ymm7 = broadcast 0.125 (xmm7 low lane used for scalar tail)

heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	addq	%rdi, %rdi		# passes = 2*tsteps
	movq	%rsi, %r8
	subq	$2, %r8			# r8 = nk = n-2
	leaq	(,%rsi,8), %r9		# r9 = SJ = 8*n
	movq	%rsi, %r10
	imulq	%rsi, %r10		# n*n
	shlq	$3, %r10		# r10 = SI = 8*n*n
	movq	%r9, %r11
	negq	%r11			# r11 = -SJ
	movq	%r10, %rbx
	negq	%rbx			# rbx = -SI
	vbroadcastsd	.LC125(%rip), %ymm7	# 0.125 in all lanes
	movq	%r8, %r14
	shrq	$2, %r14		# r14 = nkVec = nk>>2

.Lpass:
	# point at element (1,1,1) = base + SI + SJ + 8
	leaq	8(%rdx,%r10), %rbp
	addq	%r9, %rbp
	leaq	8(%rcx,%r10), %r15
	addq	%r9, %r15
	movq	%r8, %r12		# i = nk
.Li:
	movq	%r8, %r13		# j = nk
.Lj:
	movq	%r14, %rax		# vector iterations this row
	testq	%rax, %rax
	jz	.Lkv_end
.Lkv:
	vmovupd	(%rbp), %ymm0		# c
	vaddpd	%ymm0, %ymm0, %ymm1	# 2c
	vmovupd	-8(%rbp), %ymm2		# A[k-1]
	vsubpd	%ymm1, %ymm2, %ymm3	# d2k = A[k-1] - 2c
	vmovupd	8(%rbp), %ymm4		# A[k+1]
	vaddpd	%ymm4, %ymm3, %ymm3	# d2k += A[k+1]
	vmovupd	(%rbp,%r11), %ymm2	# A[j-1]
	vsubpd	%ymm1, %ymm2, %ymm5	# d2j = A[j-1] - 2c
	vmovupd	(%rbp,%r9), %ymm4	# A[j+1]
	vaddpd	%ymm4, %ymm5, %ymm5	# d2j += A[j+1]
	vmovupd	(%rbp,%rbx), %ymm2	# A[i-1]
	vsubpd	%ymm1, %ymm2, %ymm6	# d2i = A[i-1] - 2c
	vmovupd	(%rbp,%r10), %ymm4	# A[i+1]
	vaddpd	%ymm4, %ymm6, %ymm6	# d2i += A[i+1]
	vaddpd	%ymm5, %ymm3, %ymm3	# s = d2k + d2j
	vaddpd	%ymm6, %ymm3, %ymm3	# s += d2i
	vmulpd	%ymm7, %ymm3, %ymm3	# 0.125*s
	vaddpd	%ymm0, %ymm3, %ymm3	# c + 0.125*s
	vmovupd	%ymm3, (%r15)
	addq	$32, %rbp
	addq	$32, %r15
	decq	%rax
	jnz	.Lkv
.Lkv_end:
	movl	%r8d, %esi
	andl	$3, %esi		# remainder = nk & 3 (sets ZF)
	jz	.Lks_end
.Lks:
	vmovsd	(%rbp), %xmm0
	vaddsd	%xmm0, %xmm0, %xmm1
	vmovsd	-8(%rbp), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm3
	vmovsd	8(%rbp), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmovsd	(%rbp,%r11), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm5
	vmovsd	(%rbp,%r9), %xmm4
	vaddsd	%xmm4, %xmm5, %xmm5
	vmovsd	(%rbp,%rbx), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm6
	vmovsd	(%rbp,%r10), %xmm4
	vaddsd	%xmm4, %xmm6, %xmm6
	vaddsd	%xmm5, %xmm3, %xmm3
	vaddsd	%xmm6, %xmm3, %xmm3
	vmulsd	%xmm7, %xmm3, %xmm3
	vaddsd	%xmm0, %xmm3, %xmm3
	vmovsd	%xmm3, (%r15)
	addq	$8, %rbp
	addq	$8, %r15
	decq	%rsi
	jnz	.Lks
.Lks_end:
	# skip boundary k = n-1 and k = 0 of next row -> (i, j+1, 1)
	addq	$16, %rbp
	addq	$16, %r15
	decq	%r13
	jnz	.Lj
	# skip row j = n-1 of this slice and j = 0 of next -> (i+1, 1, 1)
	leaq	(%rbp,%r9,2), %rbp
	leaq	(%r15,%r9,2), %r15
	decq	%r12
	jnz	.Li
	xchgq	%rdx, %rcx		# swap src/dst for next pass
	decq	%rdi
	jnz	.Lpass

	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
	.align 8
.LC125:
	.quad	0x3FC0000000000000	# 0.125

	.section	.note.GNU-stack,"",@progbits
