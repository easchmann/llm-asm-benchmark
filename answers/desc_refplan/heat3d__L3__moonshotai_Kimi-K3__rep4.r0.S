	.text
	.globl	heat3d
	.type	heat3d, @function
heat3d:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$8, %rsp

	/* stack slot: n - 1 (loop bound for the scalar k loop) */
	lea	-1(%rsi), %rax
	mov	%rax, (%rsp)

	/* r15 = 8*n*n = bytes per i-plane */
	mov	%rsi, %r15
	imul	%rsi, %r15
	shl	$3, %r15

	/* r11 = 1 + ((n - 2) & -4) = end of the vector part over k */
	lea	-2(%rsi), %r11
	and	$-4, %r11
	inc	%r11

	/* rdi = 2 * tsteps half-steps */
	add	%rdi, %rdi

	/* ymm15 = 0.125 broadcast */
	vbroadcastsd	.LC0(%rip), %ymm15

.Lhalf:
	lea	-2(%rsi), %r8		/* i = n-2, counting down to 1 */
.Li:
	lea	-2(%rsi), %r9		/* j = n-2, counting down to 1 */
.Lj:
	/* rax = 8*((i*n + j)*n) = i*r15 + j*8*n */
	mov	%r8, %rax
	imul	%r15, %rax
	lea	(,%rsi,8), %r10
	imul	%r9, %r10
	add	%r10, %rax

	mov	%rax, %r14
	add	%rcx, %r14		/* r14 = dst line (i,j,0) */
	add	%rdx, %rax		/* rax = src line (i,j,0) */
	mov	%rax, %rbx
	sub	%r15, %rbx		/* rbx = line (i-1,j,0) */
	lea	(%rax,%r15), %rbp	/* rbp = line (i+1,j,0) */
	lea	(,%rsi,8), %r10		/* 8*n */
	mov	%rax, %r12
	sub	%r10, %r12		/* r12 = line (i,j-1,0) */
	lea	(%rax,%r10), %r13	/* r13 = line (i,j+1,0) */

	mov	$1, %r10		/* k = 1 */

	/* vector part: four k values per iteration, while k < r11 */
.Lkv:
	cmp	%r11, %r10
	jge	.Lksc
	vmovupd	(%rax,%r10,8), %ymm0	/* c */
	vaddpd	%ymm0, %ymm0, %ymm1	/* 2c */
	vmovupd	(%rbp,%r10,8), %ymm2	/* i+1 */
	vsubpd	%ymm1, %ymm2, %ymm2	/* (i+1) - 2c */
	vaddpd	(%rbx,%r10,8), %ymm2, %ymm2	/* d_i */
	vmovupd	(%r13,%r10,8), %ymm3	/* j+1 */
	vsubpd	%ymm1, %ymm3, %ymm3	/* (j+1) - 2c */
	vaddpd	(%r12,%r10,8), %ymm3, %ymm3	/* d_j */
	vmovupd	8(%rax,%r10,8), %ymm4	/* k+1 */
	vsubpd	%ymm1, %ymm4, %ymm4	/* (k+1) - 2c */
	vaddpd	-8(%rax,%r10,8), %ymm4, %ymm4	/* d_k */
	vmulpd	%ymm15, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0	/* c + 0.125*d_i */
	vmulpd	%ymm15, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm0, %ymm0	/* + 0.125*d_j */
	vmulpd	%ymm15, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0	/* + 0.125*d_k */
	vmovupd	%ymm0, (%r14,%r10,8)
	add	$4, %r10
	jmp	.Lkv

	/* scalar part: one k value per iteration, while k < n-1 */
.Lksc:
	cmp	(%rsp), %r10
	jge	.Lkd
	vmovsd	(%rax,%r10,8), %xmm0	/* c */
	vaddsd	%xmm0, %xmm0, %xmm1	/* 2c */
	vmovsd	(%rbp,%r10,8), %xmm2	/* i+1 */
	vsubsd	%xmm1, %xmm2, %xmm2	/* (i+1) - 2c */
	vaddsd	(%rbx,%r10,8), %xmm2, %xmm2	/* d_i */
	vmovsd	(%r13,%r10,8), %xmm3	/* j+1 */
	vsubsd	%xmm1, %xmm3, %xmm3	/* (j+1) - 2c */
	vaddsd	(%r12,%r10,8), %xmm3, %xmm3	/* d_j */
	vmovsd	8(%rax,%r10,8), %xmm4	/* k+1 */
	vsubsd	%xmm1, %xmm4, %xmm4	/* (k+1) - 2c */
	vaddsd	-8(%rax,%r10,8), %xmm4, %xmm4	/* d_k */
	vmulsd	%xmm15, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0	/* c + 0.125*d_i */
	vmulsd	%xmm15, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm0, %xmm0	/* + 0.125*d_j */
	vmulsd	%xmm15, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0	/* + 0.125*d_k */
	vmovsd	%xmm0, (%r14,%r10,8)
	inc	%r10
	jmp	.Lksc
.Lkd:
	dec	%r9
	jne	.Lj
	dec	%r8
	jne	.Li

	/* swap source and destination for the next half-step */
	xchg	%rdx, %rcx
	dec	%rdi
	jne	.Lhalf

	vzeroupper
	add	$8, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	heat3d, .-heat3d

	.section	.rodata
	.align 8
.LC0:
	.double	0.125

	.section	.note.GNU-stack,"",@progbits
