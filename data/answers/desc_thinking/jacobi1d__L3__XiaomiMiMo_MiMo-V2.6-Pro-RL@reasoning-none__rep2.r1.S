	.text
	.globl	jacobi1d
	.type	jacobi1d, @function
jacobi1d:
	movq	%rdi, %r8               /* r8 = tsteps */
	testq	%r8, %r8
	jle	.Ldone

	movq	%rsi, %r9               /* r9 = n */
	movq	%rdx, %r10              /* r10 = A */
	movq	%rcx, %r11              /* r11 = B */

	/* g = n - 2 = last interior index (inclusive) */
	leaq	-2(%r9), %r9

	/* xmm7 = four copies of (double)(1.0/3.0) */
	movsd	.Lc3(%rip), %xmm7
	unpcklpd %xmm7, %xmm7
	unpcklpd %xmm7, %xmm7

.Ltloop:
	/* ---------- Pass 1: B[i] = (A[i-1] + A[i] + A[i+1]) * (1/3) ---------- */
	movq	$1, %rax                /* rax = i */
	movq	%r9, %rcx
	subq	$3, %rcx                /* rcx = n - 5 = threshold */
	cmpq	%rax, %rcx
	jl	.Ls1

.Lv1:
	movups	-8(%r10,%rax,8), %xmm0  /* A[i-1], A[i], A[i+1], A[i+2] */
	movups	(%r10,%rax,8), %xmm1    /* A[i],   A[i+1], A[i+2], A[i+3] */
	movups	8(%r10,%rax,8), %xmm2   /* A[i+1], A[i+2], A[i+3], A[i+4] */
	addpd	%xmm1, %xmm0
	addpd	%xmm2, %xmm0
	mulpd	%xmm7, %xmm0
	movups	%xmm0, (%r11,%rax,8)
	addq	$4, %rax
	cmpq	%rax, %rcx
	jge	.Lv1

.Ls1:
	cmpq	%rax, %r9
	jl	.Lp1done
.Ls1loop:
	movsd	-8(%r10,%rax,8), %xmm0
	addsd	(%r10,%rax,8), %xmm0
	addsd	8(%r10,%rax,8), %xmm0
	mulsd	.Lc3(%rip), %xmm0
	movsd	%xmm0, (%r11,%rax,8)
	addq	$1, %rax
	cmpq	%rax, %r9
	jge	.Ls1loop

.Lp1done:
	/* ---------- Pass 2: A[i] = (B[i-1] + B[i] + B[i+1]) * (1/3) ---------- */
	movq	$1, %rax                /* rax = i */
	movq	%r9, %rcx
	subq	$3, %rcx                /* rcx = n - 5 */
	cmpq	%rax, %rcx
	jl	.Ls2

.Lv2:
	movups	-8(%r11,%rax,8), %xmm0
	movups	(%r11,%rax,8), %xmm1
	movups	8(%r11,%rax,8), %xmm2
	addpd	%xmm1, %xmm0
	addpd	%xmm2, %xmm0
	mulpd	%xmm7, %xmm0
	movups	%xmm0, (%r10,%rax,8)
	addq	$4, %rax
	cmpq	%rax, %rcx
	jge	.Lv2

.Ls2:
	cmpq	%rax, %r9
	jl	.Lp2done
.Ls2loop:
	movsd	-8(%r11,%rax,8), %xmm0
	addsd	(%r11,%rax,8), %xmm0
	addsd	8(%r11,%rax,8), %xmm0
	mulsd	.Lc3(%rip), %xmm0
	movsd	%xmm0, (%r10,%rax,8)
	addq	$1, %rax
	cmpq	%rax, %r9
	jge	.Ls2loop

.Lp2done:
	decq	%r8
	jg	.Ltloop

.Ldone:
	ret

	.section	.rodata
	.align	8
.Lc3:
	.quad	0x3FD5555555555555      /* 1.0/3.0 */
