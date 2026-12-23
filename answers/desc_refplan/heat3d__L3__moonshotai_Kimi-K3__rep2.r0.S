	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$24, %rsp

	/* rdi = number of half-steps = 2 * tsteps */
	addq	%rdi, %rdi

	/* r15 = 8*n*n (bytes per i-plane) */
	movq	%rsi, %r15
	imulq	%rsi, %r15
	shlq	$3, %r15

	/*(%rsp) = 8*n ; 8(%rsp) = n-1 */
	movq	%rsi, %rax
	shlq	$3, %rax
	movq	%rax, (%rsp)
	leaq	-1(%rsi), %rax
	movq	%rax, 8(%rsp)

	/* r11 = 1 + ((n-2) & -4) : k where the vector part ends */
	leaq	-2(%rsi), %r11
	andq	$-4, %r11
	incq	%r11

	vbroadcastsd	.LC0(%rip), %ymm15

.Lhalf:
	movq	$1, %r8			/* i = 1 */
.Li:
	cmpq	8(%rsp), %r8		/* while i < n-1 */
	jge	.Lhalf_done
	movq	$1, %r9			/* j = 1 */
.Lj:
	cmpq	8(%rsp), %r9		/* while j < n-1 */
	jge	.Lj_done

	/* rax = &src(i,j,0) = src + 8*((i*n + j)*n) */
	movq	%r8, %rax
	imulq	%r15, %rax		/* i*8*n*n */
	movq	%r9, %r10
	imulq	(%rsp), %r10		/* j*8*n */
	addq	%r10, %rax
	addq	%rdx, %rax

	/* the six neighbour lines and the destination line */
	movq	%rax, %rbx
	subq	%r15, %rbx		/* (i-1,j,0) */
	leaq	(%rax,%r15), %rbp	/* (i+1,j,0) */
	movq	%rax, %r12
	subq	(%rsp), %r12		/* (i,j-1,0) */
	movq	%rax, %r13
	addq	(%rsp), %r13		/* (i,j+1,0) */
	movq	%rax, %r14
	subq	%rdx, %r14
	addq	%rcx, %r14		/* dst(i,j,0) */

	movq	$1, %r10		/* k = 1 */
.Lkv:
	cmpq	%r11, %r10		/* vector part while k < r11 */
	jge	.Lks_test
	vmovupd	(%rax,%r10,8), %ymm0	/* c */
	vaddpd	%ymm0, %ymm0, %ymm1	/* 2c */
	vmovupd	(%rbp,%r10,8), %ymm2
	vsubpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%rbx,%r10,8), %ymm3
	vaddpd	%ymm3, %ymm2, %ymm2	/* d_i */
	vmovupd	(%r13,%r10,8), %ymm3
	vsubpd	%ymm1, %ymm3, %ymm3
	vmovupd	(%r12,%r10,8), %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3	/* d_j */
	vmovupd	8(%rax,%r10,8), %ymm4
	vsubpd	%ymm1, %ymm4, %ymm4
	vmovupd	-8(%rax,%r10,8), %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4	/* d_k */
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	vmovupd	%ymm0, (%r14,%r10,8)
	addq	$4, %r10
	jmp	.Lkv
.Lks_test:
	cmpq	8(%rsp), %r10		/* scalar part while k < n-1 */
	jge	.Lk_done
.Lks:
	vmovsd	(%rax,%r10,8), %xmm0	/* c */
	vaddsd	%xmm0, %xmm0, %xmm1	/* 2c */
	vmovsd	(%rbp,%r10,8), %xmm2
	vsubsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%rbx,%r10,8), %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2	/* d_i */
	vmovsd	(%r13,%r10,8), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vmovsd	(%r12,%r10,8), %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3	/* d_j */
	vmovsd	8(%rax,%r10,8), %xmm4
	vsubsd	%xmm1, %xmm4, %xmm4
	vmovsd	-8(%rax,%r10,8), %xmm5
	vaddsd	%xmm5, %xmm4, %xmm4	/* d_k */
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vmulsd	%xmm15, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0
	vmulsd	%xmm15, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%r10,8)
	incq	%r10
	jmp	.Lks_test
.Lk_done:
	incq	%r9
	jmp	.Lj
.Lj_done:
	incq	%r8
	jmp	.Li
.Lhalf_done:
	xchgq	%rdx, %rcx		/* swap source and destination */
	decq	%rdi
	jnz	.Lhalf

	vzeroupper
	addq	$24, %rsp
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
.LC0:
	.double	0.125

	.section	.note.GNU-stack,"",@progbits
