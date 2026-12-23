	.text
	.globl	tri_left_apply
	.type	tri_left_apply, @function

/* void tri_left_apply(double *X, long cols, const double *L,
                       double factor, long dim)
   rdi = X, rsi = cols, rdx = L, xmm0 = factor, rcx = dim

   X := factor * (L^T * X),  L unit lower triangular (dim x dim)
   Y(i,j) = X(i,j) + sum_{k>i} L(k,i)*X(k,j)                      */

tri_left_apply:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13

	testq	%rsi, %rsi
	jle	.Ldone
	testq	%rcx, %rcx
	jle	.Ldone

	vbroadcastsd %xmm0, %ymm15	/* factor in all lanes      */
	movq	%rcx, %r9
	shlq	$3, %r9			/* r9  = dim*8  (col stride) */
	leaq	(%r9,%r9,2), %r8	/* r8  = 3*dim*8             */
	leaq	.Lmasks(%rip), %rbx	/* tail mask table           */

/* ===================== 4 columns at a time ===================== */
.Lcolblk:
	cmpq	$4, %rsi
	jl	.Lcol1chk

	xorq	%rbp, %rbp		/* i = 0                     */
	movq	%rdx, %rax		/* Lcol = L + i*dim          */
.Li4:
	movq	%rcx, %r10
	subq	%rbp, %r10
	decq	%r10			/* n = dim-1-i               */
	leaq	8(%rax,%rbp,8), %r12	/* Lp = &L(i+1,i)            */
	leaq	8(%rdi,%rbp,8), %r13	/* xp = &X(i+1,j)            */

	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7

.Lk4:
	cmpq	$4, %r10
	jl	.Lk4tail
	vmovupd	(%r12), %ymm0
	vmovupd	(%r13), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm4, %ymm4
	vmovupd	(%r13,%r9,1), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm5, %ymm5
	vmovupd	(%r13,%r9,2), %ymm3
	vmulpd	%ymm0, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm6, %ymm6
	vmovupd	(%r13,%r8,1), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm7, %ymm7
	addq	$32, %r12
	addq	$32, %r13
	subq	$4, %r10
	jmp	.Lk4

.Lk4tail:				/* r10 in 0..3               */
	shlq	$5, %r10
	vmovupd	(%rbx,%r10,1), %ymm2	/* lane mask                 */
	vmaskmovpd (%r12), %ymm2, %ymm0
	vmaskmovpd (%r13), %ymm2, %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm4, %ymm4
	vmaskmovpd (%r13,%r9,1), %ymm2, %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm5, %ymm5
	vmaskmovpd (%r13,%r9,2), %ymm2, %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm6, %ymm6
	vmaskmovpd (%r13,%r8,1), %ymm2, %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm7, %ymm7

	/* reduce the 4 accumulators to [s0 s1 s2 s3] */
	vhaddpd	%ymm5, %ymm4, %ymm0	/* [a0lo a1lo a0hi a1hi]     */
	vhaddpd	%ymm7, %ymm6, %ymm1	/* [a2lo a3lo a2hi a3hi]     */
	vperm2f128 $0x20, %ymm1, %ymm0, %ymm2
	vperm2f128 $0x31, %ymm1, %ymm0, %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2

	/* gather X(i, j..j+3), add, scale, scatter back */
	leaq	(%rdi,%rbp,8), %r11
	vmovsd	(%r11), %xmm0
	vmovhpd	(%r11,%r9,1), %xmm0, %xmm0
	vmovsd	(%r11,%r9,2), %xmm1
	vmovhpd	(%r11,%r8,1), %xmm1, %xmm1
	vinsertf128 $1, %xmm1, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm2, %ymm2
	vmulpd	%ymm15, %ymm2, %ymm2
	vmovsd	%xmm2, (%r11)
	vmovhpd	%xmm2, (%r11,%r9,1)
	vextractf128 $1, %ymm2, %xmm3
	vmovsd	%xmm3, (%r11,%r9,2)
	vmovhpd	%xmm3, (%r11,%r8,1)

	incq	%rbp
	addq	%r9, %rax		/* next column of L          */
	cmpq	%rcx, %rbp
	jl	.Li4

	leaq	(%rdi,%r9,4), %rdi	/* advance 4 columns of X    */
	subq	$4, %rsi
	jmp	.Lcolblk

/* ===================== leftover columns ======================== */
.Lcol1chk:
	testq	%rsi, %rsi
	jle	.Ldone
.Lcol1:
	xorq	%rbp, %rbp
	movq	%rdx, %rax
.Li1:
	movq	%rcx, %r10
	subq	%rbp, %r10
	decq	%r10			/* n = dim-1-i               */
	leaq	8(%rax,%rbp,8), %r12
	leaq	8(%rdi,%rbp,8), %r13
	vxorpd	%ymm4, %ymm4, %ymm4
.Lk1:
	cmpq	$4, %r10
	jl	.Lk1tail
	vmovupd	(%r12), %ymm0
	vmovupd	(%r13), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm4, %ymm4
	addq	$32, %r12
	addq	$32, %r13
	subq	$4, %r10
	jmp	.Lk1
.Lk1tail:
	shlq	$5, %r10
	vmovupd	(%rbx,%r10,1), %ymm2
	vmaskmovpd (%r12), %ymm2, %ymm0
	vmaskmovpd (%r13), %ymm2, %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vaddpd	%ymm1, %ymm4, %ymm4

	vextractf128 $1, %ymm4, %xmm1
	vaddpd	%xmm1, %xmm4, %xmm1
	vhaddpd	%xmm1, %xmm1, %xmm1
	vaddsd	(%rdi,%rbp,8), %xmm1, %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdi,%rbp,8)

	incq	%rbp
	addq	%r9, %rax
	cmpq	%rcx, %rbp
	jl	.Li1

	addq	%r9, %rdi
	decq	%rsi
	jnz	.Lcol1

.Ldone:
	vzeroupper
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	tri_left_apply, .-tri_left_apply

	.section .rodata
	.align	32
.Lmasks:
	.quad	0, 0, 0, 0			/* 0 active lanes */
	.quad	-1, 0, 0, 0			/* 1 active lane  */
	.quad	-1, -1, 0, 0			/* 2 active lanes */
	.quad	-1, -1, -1, 0			/* 3 active lanes */

	.section .note.GNU-stack,"",@progbits
