	.text
	.globl	jacobi1d
	.type	jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi1d:
	testq	%rdi, %rdi
	jle	.Lret			# nothing to do if tsteps <= 0

	vbroadcastsd	.LCthree(%rip), %ymm7	# ymm7 = {3.0, 3.0, 3.0, 3.0}
	leaq	-5(%rsi), %r8		# max i handled by the 4-wide vector loop
	leaq	-2(%rsi), %r9		# last interior index (n-2)

.Ltstep:
	# ---- Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3, i = 1..n-2 ----
	movq	$1, %rax
.Lvec1:
	cmpq	%r8, %rax
	jg	.Lscal1
	vmovupd	-8(%rdx,%rax,8), %ymm0	# A[i-1 .. i+2]
	vmovupd	(%rdx,%rax,8), %ymm1	# A[i   .. i+3]
	vmovupd	8(%rdx,%rax,8), %ymm2	# A[i+1 .. i+4]
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm7, %ymm0, %ymm0
	vmovupd	%ymm0, (%rcx,%rax,8)	# B[i .. i+3]
	addq	$4, %rax
	jmp	.Lvec1
.Lscal1:
	cmpq	%r9, %rax
	jg	.Lphase2
	vmovsd	-8(%rdx,%rax,8), %xmm0
	vmovsd	(%rdx,%rax,8), %xmm1
	vmovsd	8(%rdx,%rax,8), %xmm2
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vdivsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lscal1

	# ---- Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3, i = 1..n-2 ----
.Lphase2:
	movq	$1, %rax
.Lvec2:
	cmpq	%r8, %rax
	jg	.Lscal2
	vmovupd	-8(%rcx,%rax,8), %ymm0	# B[i-1 .. i+2]
	vmovupd	(%rcx,%rax,8), %ymm1	# B[i   .. i+3]
	vmovupd	8(%rcx,%rax,8), %ymm2	# B[i+1 .. i+4]
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vdivpd	%ymm7, %ymm0, %ymm0
	vmovupd	%ymm0, (%rdx,%rax,8)	# A[i .. i+3]
	addq	$4, %rax
	jmp	.Lvec2
.Lscal2:
	cmpq	%r9, %rax
	jg	.Lnext
	vmovsd	-8(%rcx,%rax,8), %xmm0
	vmovsd	(%rcx,%rax,8), %xmm1
	vmovsd	8(%rcx,%rax,8), %xmm2
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0
	vdivsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx,%rax,8)
	incq	%rax
	jmp	.Lscal2

.Lnext:
	decq	%rdi
	jg	.Ltstep

.Lret:
	vzeroupper
	ret
	.size	jacobi1d, .-jacobi1d

	.section	.rodata
	.align 8
.LCthree:
	.double	3.0

	.section	.note.GNU-stack,"",@progbits
