	.file	"trmm.S"
	.text
	.globl	trmm
	.type	trmm, @function

trmm:
	# m in rdi, n in rsi, A in rdx, B in rcx, alpha in xmm0
	pushq	%rbx
	pushq	%r12

	# r12 = n & -4
	movq	%rsi, %r12
	andq	$-4, %r12

	# broadcast alpha to ymm0
	vbroadcastsd	%xmm0, %ymm0

	# row loop: i = 0
	movq	$0, %r9

.Lrow_loop:
	cmpq	%rdi, %r9
	jge	.Ldone

	# r8 = B + 8*n*i
	movq	%rsi, %r11
	imulq	%r9, %r11
	shlq	$3, %r11
	leaq	(%rcx,%r11), %r8

	# inner loop: k = i+1 ... m-1
	leaq	1(%r9), %rbx	# rbx = k
	cmpq	%rdi, %rbx
	jge	.Lscale_row

.Lk_loop:
	cmpq	%rdi, %rbx
	jge	.Lscale_row

	# rax = A + 8*(k*m + i)
	movq	%rbx, %rax
	imulq	%rdi, %rax
	addq	%r9, %rax
	shlq	$3, %rax
	leaq	(%rdx,%rax), %rax

	# load A[k][i], broadcast to ymm2
	vmovsd	(%rax), %xmm2
	vbroadcastsd	%xmm2, %ymm2

	# r10 = B + 8*n*k
	movq	%rsi, %r10
	imulq	%rbx, %r10
	shlq	$3, %r10
	leaq	(%rcx,%r10), %r10

	# Vector part: j = 0 to r12-1 step 4
	movq	$0, %r11
.Lvec_loop:
	cmpq	%r12, %r11
	jge	.Lscalar_part
	vmovupd	(%r10,%r11,8), %ymm3
	vmulps	%ymm2, %ymm3, %ymm4
	vaddps	(%r8,%r11,8), %ymm4	# wait, ymm4 has 4 doubles, but ymm is 256 bits = 4 doubles
	# Actually ymm holds 4 doubles (256/64=4). But vmulps operates on floats!
	# I need to use vfmul or vfmadd for doubles, or use separate mul/add with vd types
	# For doubles: vmulpd, vaddpd
	vmovupd	(%r10,%r11,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm4
	vaddpd	(%r8,%r11,8), %ymm4, %ymm4
	vmovupd	%ymm4, (%r8,%r11,8)
	addq	$32, %r11	# 4 doubles * 8 bytes = 32 bytes
	jmp	.Lvec_loop

.Lscalar_part:
	movq	%r12, %r11	# r11 = scalar start index
.Lscalar_loop:
	cmpq	%rsi, %r11
	jge	.Lnext_k
	vmovsd	(%r10,%r11,8), %xmm3
	vmulpd	%ymm2, %xmm3, %xmm4	# hmm, vmulpd with ymm and xmm? Let me check
	# Actually I should use the scalar multiply
	vmulsd	%ymm2, %xmm3, %xmm3	# multiply low double
	vaddsd	(%r8,%r11,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%r8,%r11,8)
	addq	$1, %r11
	jmp	.Lscalar_loop

.Lnext_k:
	addq	$1, %rbx
	jmp	.Lk_loop

.Lscale_row:
	# Scale row i by alpha: B[i][j] *= alpha for all j
	# Vector part: j = 0 to r12-1 step 4
	movq	$0, %r11
.Lscale_vec:
	cmpq	%r12, %r11
	jge	.Lscale_scalar
	vmovupd	(%r8,%r11,8), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vmovupd	%ymm3, (%r8,%r11,8)
	addq	$32, %r11
	jmp	.Lscale_vec

.Lscale_scalar:
	movq	%r12, %r11
.Lscale_scalar_loop:
	cmpq	%rsi, %r11
	jge	.Lnext_row
	vmulsd	%ymm0, (%r8,%r11,8), (%r8,%r11,8)
	addq	$1, %r11
	jmp	.Lscale_scalar_loop

.Lnext_row:
	addq	$1, %r9
	jmp	.Lrow_loop

.Ldone:
	popq	%r12
	popq	%rbx
	vzeroupper
	ret

	.size	trmm, .-trmm
