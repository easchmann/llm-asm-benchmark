	.section .rodata
	.p2align 3
.Lheat3d_eighth:
	.double 0.125

	.text
	.globl heat3d
	.type heat3d, @function
	.p2align 4
heat3d:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r15		/* number of time steps */
	movq %rsi, %r14		/* n */
	movq %rdx, %r12		/* A */
	movq %rcx, %r13		/* B */

	/* Byte strides between adjacent j rows and i planes. */
	movq %r14, %rbp
	shlq $3, %rbp		/* n * 8 */
	movq %r14, %rbx
	imulq %r14, %rbx
	shlq $3, %rbx		/* n * n * 8 */

	movq %rbp, %rax
	negq %rax		/* negative j stride */
	movq %rbx, %rdi
	negq %rdi		/* negative i stride */

	vbroadcastsd .Lheat3d_eighth(%rip), %ymm5

.Ltime_loop:
	movq %r12, %r10		/* source: initially A */
	movq %r13, %r11		/* destination: initially B */

.Lsweep:
	movq $1, %r8		/* i */

.Li_loop:
	movq $1, %r9		/* j */

.Lj_loop:
	/* Form pointers to (i,j,1) in the source and destination. */
	movq %r8, %rsi
	imulq %r14, %rsi
	addq %r9, %rsi
	imulq %r14, %rsi	/* (i*n+j)*n */
	leaq (%r10,%rsi,8), %rdx
	leaq (%r11,%rsi,8), %rsi
	addq $8, %rdx
	addq $8, %rsi

	movq %r14, %rcx
	subq $2, %rcx		/* number of interior k elements */

	cmpq $4, %rcx
	jl .Ltail_test

	/* Four adjacent k values at a time. */
.Lvector_loop:
	vmovupd (%rdx), %ymm0			/* centre */
	vmovupd -8(%rdx), %ymm1
	vaddpd 8(%rdx), %ymm1, %ymm1
	vaddpd %ymm0, %ymm0, %ymm2		/* 2 * centre */
	vsubpd %ymm2, %ymm1, %ymm1
	vmulpd %ymm5, %ymm1, %ymm1

	vmovupd (%rdx,%rax), %ymm3		/* j-1 and j+1 */
	vaddpd (%rdx,%rbp), %ymm3, %ymm3
	vsubpd %ymm2, %ymm3, %ymm3
	vmulpd %ymm5, %ymm3, %ymm3
	vaddpd %ymm3, %ymm1, %ymm1

	vmovupd (%rdx,%rdi), %ymm4		/* i-1 and i+1 */
	vaddpd (%rdx,%rbx), %ymm4, %ymm4
	vsubpd %ymm2, %ymm4, %ymm4
	vmulpd %ymm5, %ymm4, %ymm4
	vaddpd %ymm4, %ymm1, %ymm1

	vaddpd %ymm0, %ymm1, %ymm1
	vmovupd %ymm1, (%rsi)

	addq $32, %rdx
	addq $32, %rsi
	subq $4, %rcx
	cmpq $4, %rcx
	jge .Lvector_loop

.Ltail_test:
	testq %rcx, %rcx
	je .Lrow_done

	/* Remaining one to three values, or the entire row when n < 6. */
.Lscalar_loop:
	vmovsd (%rdx), %xmm0
	vmovsd -8(%rdx), %xmm1
	vaddsd 8(%rdx), %xmm1, %xmm1
	vaddsd %xmm0, %xmm0, %xmm2
	vsubsd %xmm2, %xmm1, %xmm1
	vmulsd %xmm5, %xmm1, %xmm1

	vmovsd (%rdx,%rax), %xmm3
	vaddsd (%rdx,%rbp), %xmm3, %xmm3
	vsubsd %xmm2, %xmm3, %xmm3
	vmulsd %xmm5, %xmm3, %xmm3
	vaddsd %xmm3, %xmm1, %xmm1

	vmovsd (%rdx,%rdi), %xmm4
	vaddsd (%rdx,%rbx), %xmm4, %xmm4
	vsubsd %xmm2, %xmm4, %xmm4
	vmulsd %xmm5, %xmm4, %xmm4
	vaddsd %xmm4, %xmm1, %xmm1

	vaddsd %xmm0, %xmm1, %xmm1
	vmovsd %xmm1, (%rsi)

	addq $8, %rdx
	addq $8, %rsi
	decq %rcx
	jne .Lscalar_loop

.Lrow_done:
	incq %r9
	leaq -1(%r14), %rsi
	cmpq %rsi, %r9
	jne .Lj_loop

	incq %r8
	leaq -1(%r14), %rsi
	cmpq %rsi, %r8
	jne .Li_loop

	/* Swap source and destination.  Two sweeps make one time step. */
	xchgq %r10, %r11
	cmpq %r12, %r10
	jne .Lsweep

	decq %r15
	jne .Ltime_loop

	vzeroupper
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret
	.size heat3d, .-heat3d

	.section .note.GNU-stack,"",@progbits
