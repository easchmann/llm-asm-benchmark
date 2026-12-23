/* heat3d(tsteps, n, A, B) - x86-64, System V ABI, AT&T syntax, AVX (no AVX-512). */

	.file	"heat3d.S"

	.section	.rodata
	.align	32
.LC125x4:
	.double	0.125, 0.125, 0.125, 0.125
	.align	8
.LC125:
	.double	0.125

	.text
	.globl	heat3d
	.type	heat3d, @function
	.p2align	4,,15
heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* rdi = tsteps, rsi = n, rdx = A, rcx = B */

	leaq	(%rdi,%rdi), %r12	/* r12 = 2*tsteps half sweeps       */
	leaq	-2(%rsi), %r13		/* r13 = n-2 (trip count per axis)  */
	leaq	(,%rsi,8), %r14		/* r14 = +n*8    (j stride)         */
	movq	%rsi, %r15
	imulq	%rsi, %r15		/* r15 = n*n                       */
	salq	$3, %r15		/* r15 = +n*n*8  (i stride)         */
	movq	%r14, %r8
	negq	%r8			/* r8  = -n*8                      */
	movq	%r15, %r9
	negq	%r9			/* r9  = -n*n*8                    */
	movq	%rdx, %rax		/* rax = source base               */
	movq	%rcx, %rdx		/* rdx = destination base          */

	testq	%r12, %r12
	jz	.Ldone

	.p2align	4
.Lhalf:
	/* pointers to element (1,1,1) of source and destination */
	leaq	8(%rax,%r15), %rsi
	addq	%r14, %rsi
	leaq	8(%rdx,%r15), %rdi
	addq	%r14, %rdi
	movq	%r13, %rbx		/* i counter (1 .. n-2)            */
.Lplane:
	movq	%r13, %r11		/* j counter (1 .. n-2)            */
.Lrow:
	movq	%rsi, %rbp		/* src cursor                      */
	movq	%rdi, %r10		/* dst cursor                      */
	movq	%r13, %rcx		/* k counter (1 .. n-2)            */

	/* ---- vector body: 4 consecutive k values ------------------------- */
.Lkvec:
	cmpq	$4, %rcx
	jb	.Lktail
	vmovupd	(%rbp), %ymm0		/* c                               */
	vaddpd	%ymm0, %ymm0, %ymm8	/* 2c                              */
	vmovupd	-8(%rbp), %ymm4		/* A(i,j,k-1 .. k+2)               */
	vmovupd	8(%rbp), %ymm5		/* A(i,j,k+1 .. k+4)               */
	vaddpd	%ymm5, %ymm4, %ymm4
	vsubpd	%ymm8, %ymm4, %ymm4	/* dk                              */
	vmovupd	(%rbp,%r14,1), %ymm5	/* A(i,j+1,*)                      */
	vmovupd	(%rbp,%r8,1), %ymm6	/* A(i,j-1,*)                      */
	vaddpd	%ymm6, %ymm5, %ymm5
	vsubpd	%ymm8, %ymm5, %ymm5	/* dj                              */
	vmovupd	(%rbp,%r15,1), %ymm6	/* A(i+1,j,*)                      */
	vmovupd	(%rbp,%r9,1), %ymm7	/* A(i-1,j,*)                      */
	vaddpd	%ymm7, %ymm6, %ymm6
	vsubpd	%ymm8, %ymm6, %ymm6	/* di                              */
	vaddpd	%ymm5, %ymm4, %ymm4
	vaddpd	%ymm6, %ymm4, %ymm4	/* dk+dj+di                        */
	vmulpd	.LC125x4(%rip), %ymm4, %ymm4
	vaddpd	%ymm0, %ymm4, %ymm4	/* c + 0.125*(dk+dj+di)            */
	vmovupd	%ymm4, (%r10)
	addq	$32, %rbp
	addq	$32, %r10
	subq	$4, %rcx
	jmp	.Lkvec

	/* ---- scalar tail: last 0..3 values of the row -------------------- */
.Lktail:
	testq	%rcx, %rcx
	jz	.Lrowend
.Lks:
	vmovsd	(%rbp), %xmm0		/* c                               */
	vaddsd	%xmm0, %xmm0, %xmm8	/* 2c                              */
	vmovsd	-8(%rbp), %xmm4
	vaddsd	8(%rbp), %xmm4, %xmm4
	vsubsd	%xmm8, %xmm4, %xmm4	/* dk                              */
	vmovsd	(%rbp,%r14,1), %xmm5
	vaddsd	(%rbp,%r8,1), %xmm5, %xmm5
	vsubsd	%xmm8, %xmm5, %xmm5	/* dj                              */
	vmovsd	(%rbp,%r15,1), %xmm6
	vaddsd	(%rbp,%r9,1), %xmm6, %xmm6
	vsubsd	%xmm8, %xmm6, %xmm6	/* di                              */
	vaddsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm6, %xmm4, %xmm4	/* dk+dj+di                        */
	vmulsd	.LC125(%rip), %xmm4, %xmm4
	vaddsd	%xmm0, %xmm4, %xmm4
	vmovsd	%xmm4, (%r10)
	addq	$8, %rbp
	addq	$8, %r10
	decq	%rcx
	jnz	.Lks

	/* ---- loop advances --------------------------------------------- */
.Lrowend:
	addq	%r14, %rsi
	addq	%r14, %rdi
	decq	%r11
	jnz	.Lrow
	leaq	(%rsi,%r14,2), %rsi	/* to (i+1,1,1): skip last & first rows */
	leaq	(%rdi,%r14,2), %rdi
	decq	%rbx
	jnz	.Lplane
	xchgq	%rax, %rdx		/* swap source and destination         */
	decq	%r12
	jnz	.Lhalf

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	heat3d, .-heat3d

	.section	.note.GNU-stack,"",@progbits
