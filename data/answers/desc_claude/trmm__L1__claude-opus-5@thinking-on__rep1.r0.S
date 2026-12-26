	.text
	.globl	trmm
	.type	trmm, @function
/* void trmm(long m, long n, double alpha, const double *A, double *B)
   rdi=m  rsi=n  xmm0=alpha  rdx=A  rcx=B
   persistent: rdi=m rsi=n rdx=A rcx=B r8=rowA(m*8) r9=rowB(n*8) ymm15=alpha
   stack: 0=WC 8=ilim 16=jstart 24=jend 32=jend4 48=Asave          */
trmm:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$64, %rsp

	vbroadcastsd %xmm0, %ymm15

	mov	%rdi, %r8
	shl	$3, %r8			/* rowA = m*8 */
	mov	%rsi, %r9
	shl	$3, %r9			/* rowB = n*8 */

	/* WC = clamp(32768/m, 32, 512) rounded down to multiple of 4 */
	mov	%rdx, 48(%rsp)
	mov	$32768, %rax
	xor	%edx, %edx
	div	%rdi
	cmp	$32, %rax
	jae	.Lwc1
	mov	$32, %rax
.Lwc1:
	cmp	$512, %rax
	jbe	.Lwc2
	mov	$512, %rax
.Lwc2:
	and	$-4, %rax
	mov	%rax, 0(%rsp)
	mov	48(%rsp), %rdx		/* restore A */

	mov	%rdi, %rax
	and	$-4, %rax
	mov	%rax, 8(%rsp)		/* ilim = m & ~3 */
	movq	$0, 16(%rsp)		/* jstart = 0 */

/* ---------------- column strip loop ---------------- */
.Lstrip:
	mov	16(%rsp), %rax
	add	0(%rsp), %rax
	cmp	%rsi, %rax
	jle	.Lstrip1
	mov	%rsi, %rax
.Lstrip1:
	mov	%rax, 24(%rsp)		/* jend */
	sub	16(%rsp), %rax
	and	$-4, %rax
	add	16(%rsp), %rax
	mov	%rax, 32(%rsp)		/* jend4 */

	xor	%r10, %r10		/* i0 = 0 */

/* ---------------- 4-row block loop ---------------- */
.Lblk:
	cmp	8(%rsp), %r10
	jge	.Lblkdone

	mov	%r10, %rax
	imul	%r9, %rax
	lea	(%rcx,%rax,1), %rbx	/* rbx = &B[i0][0] */

	lea	4(%r10), %rax
	imul	%r8, %rax
	add	%rdx, %rax
	lea	(%rax,%r10,8), %r14	/* r14 = &A[i0+4][i0] */

	mov	16(%rsp), %r11		/* j */
	mov	32(%rsp), %r12		/* jend4 */
	cmp	%r12, %r11
	jge	.Lblkrem

/* ---- 4 rows x 4 columns kernel ---- */
.Lblkj4:
	lea	(%rbx,%r11,8), %rax
	vmovupd	(%rax), %ymm0
	add	%r9, %rax
	vmovupd	(%rax), %ymm4
	vmovapd	%ymm4, %ymm1
	add	%r9, %rax
	vmovupd	(%rax), %ymm5
	vmovapd	%ymm5, %ymm2
	add	%r9, %rax
	vmovupd	(%rax), %ymm6
	vmovapd	%ymm6, %ymm3
	add	%r9, %rax		/* &B[i0+4][j] */
	mov	%rax, %r15
	mov	%r14, %rbp
	mov	%rdi, %r13
	sub	%r10, %r13
	sub	$4, %r13		/* kcnt = m-i0-4 */
	jle	.Lblkj4kd
.Lblkj4k:
	vmovupd	(%r15), %ymm7
	vbroadcastsd (%rbp), %ymm8
	vbroadcastsd 8(%rbp), %ymm9
	vbroadcastsd 16(%rbp), %ymm10
	vbroadcastsd 24(%rbp), %ymm11
	vmulpd	%ymm7, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm0, %ymm0
	vmulpd	%ymm7, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm1, %ymm1
	vmulpd	%ymm7, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm2, %ymm2
	vmulpd	%ymm7, %ymm11, %ymm11
	vaddpd	%ymm11, %ymm3, %ymm3
	add	%r8, %rbp
	add	%r9, %r15
	dec	%r13
	jnz	.Lblkj4k
.Lblkj4kd:
	/* intra-block couplings, from original rows in ymm4/5/6 */
	mov	%r14, %rax
	sub	%r8, %rax
	sub	%r8, %rax
	sub	%r8, %rax		/* &A[i0+1][i0] */
	vbroadcastsd (%rax), %ymm8
	vmulpd	%ymm4, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm0, %ymm0
	add	%r8, %rax		/* &A[i0+2][i0] */
	vbroadcastsd (%rax), %ymm8
	vbroadcastsd 8(%rax), %ymm9
	vmulpd	%ymm5, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm0, %ymm0
	vmulpd	%ymm5, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm1, %ymm1
	add	%r8, %rax		/* &A[i0+3][i0] */
	vbroadcastsd (%rax), %ymm8
	vbroadcastsd 8(%rax), %ymm9
	vbroadcastsd 16(%rax), %ymm10
	vmulpd	%ymm6, %ymm8, %ymm8
	vaddpd	%ymm8, %ymm0, %ymm0
	vmulpd	%ymm6, %ymm9, %ymm9
	vaddpd	%ymm9, %ymm1, %ymm1
	vmulpd	%ymm6, %ymm10, %ymm10
	vaddpd	%ymm10, %ymm2, %ymm2

	lea	(%rbx,%r11,8), %rax
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rax)
	add	%r9, %rax
	vmulpd	%ymm15, %ymm1, %ymm1
	vmovupd	%ymm1, (%rax)
	add	%r9, %rax
	vmulpd	%ymm15, %ymm2, %ymm2
	vmovupd	%ymm2, (%rax)
	add	%r9, %rax
	vmulpd	%ymm15, %ymm3, %ymm3
	vmovupd	%ymm3, (%rax)

	add	$4, %r11
	cmp	%r12, %r11
	jl	.Lblkj4

/* ---- 4 rows x 1 column (column remainder) ---- */
.Lblkrem:
	mov	24(%rsp), %r12
	cmp	%r12, %r11
	jge	.Lblknext
.Lblkj1:
	lea	(%rbx,%r11,8), %rax
	vmovsd	(%rax), %xmm0
	add	%r9, %rax
	vmovsd	(%rax), %xmm4
	vmovapd	%xmm4, %xmm1
	add	%r9, %rax
	vmovsd	(%rax), %xmm5
	vmovapd	%xmm5, %xmm2
	add	%r9, %rax
	vmovsd	(%rax), %xmm6
	vmovapd	%xmm6, %xmm3
	add	%r9, %rax
	mov	%rax, %r15
	mov	%r14, %rbp
	mov	%rdi, %r13
	sub	%r10, %r13
	sub	$4, %r13
	jle	.Lblkj1kd
.Lblkj1k:
	vmovsd	(%r15), %xmm7
	vmovsd	(%rbp), %xmm8
	vmulsd	%xmm7, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm0, %xmm0
	vmovsd	8(%rbp), %xmm9
	vmulsd	%xmm7, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm1, %xmm1
	vmovsd	16(%rbp), %xmm10
	vmulsd	%xmm7, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm2, %xmm2
	vmovsd	24(%rbp), %xmm11
	vmulsd	%xmm7, %xmm11, %xmm11
	vaddsd	%xmm11, %xmm3, %xmm3
	add	%r8, %rbp
	add	%r9, %r15
	dec	%r13
	jnz	.Lblkj1k
.Lblkj1kd:
	mov	%r14, %rax
	sub	%r8, %rax
	sub	%r8, %rax
	sub	%r8, %rax
	vmovsd	(%rax), %xmm8
	vmulsd	%xmm4, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm0, %xmm0
	add	%r8, %rax
	vmovsd	(%rax), %xmm8
	vmulsd	%xmm5, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm0, %xmm0
	vmovsd	8(%rax), %xmm9
	vmulsd	%xmm5, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm1, %xmm1
	add	%r8, %rax
	vmovsd	(%rax), %xmm8
	vmulsd	%xmm6, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm0, %xmm0
	vmovsd	8(%rax), %xmm9
	vmulsd	%xmm6, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm1, %xmm1
	vmovsd	16(%rax), %xmm10
	vmulsd	%xmm6, %xmm10, %xmm10
	vaddsd	%xmm10, %xmm2, %xmm2

	lea	(%rbx,%r11,8), %rax
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rax)
	add	%r9, %rax
	vmulsd	%xmm15, %xmm1, %xmm1
	vmovsd	%xmm1, (%rax)
	add	%r9, %rax
	vmulsd	%xmm15, %xmm2, %xmm2
	vmovsd	%xmm2, (%rax)
	add	%r9, %rax
	vmulsd	%xmm15, %xmm3, %xmm3
	vmovsd	%xmm3, (%rax)

	inc	%r11
	cmp	%r12, %r11
	jl	.Lblkj1

.Lblknext:
	add	$4, %r10
	jmp	.Lblk

/* ---------------- trailing rows (m % 4), done last ---------------- */
.Lblkdone:
	mov	8(%rsp), %r10		/* i = ilim */
.Ltrow:
	cmp	%rdi, %r10
	jge	.Lstripnext

	mov	%r10, %rax
	imul	%r9, %rax
	lea	(%rcx,%rax,1), %rbx	/* &B[i][0] */
	lea	1(%r10), %rax
	imul	%r8, %rax
	add	%rdx, %rax
	lea	(%rax,%r10,8), %r14	/* &A[i+1][i] */

	mov	16(%rsp), %r11
	mov	32(%rsp), %r12
	cmp	%r12, %r11
	jge	.Ltrem
.Ltj4:
	lea	(%rbx,%r11,8), %rax
	vmovupd	(%rax), %ymm0
	mov	%r14, %rbp
	lea	(%rax,%r9,1), %r15
	mov	%rdi, %r13
	sub	%r10, %r13
	dec	%r13
	jle	.Ltj4kd
.Ltj4k:
	vbroadcastsd (%rbp), %ymm1
	vmulpd	(%r15), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	add	%r8, %rbp
	add	%r9, %r15
	dec	%r13
	jnz	.Ltj4k
.Ltj4kd:
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%rax)
	add	$4, %r11
	cmp	%r12, %r11
	jl	.Ltj4
.Ltrem:
	mov	24(%rsp), %r12
	cmp	%r12, %r11
	jge	.Ltnext
.Ltj1:
	lea	(%rbx,%r11,8), %rax
	vmovsd	(%rax), %xmm0
	mov	%r14, %rbp
	lea	(%rax,%r9,1), %r15
	mov	%rdi, %r13
	sub	%r10, %r13
	dec	%r13
	jle	.Ltj1kd
.Ltj1k:
	vmovsd	(%rbp), %xmm1
	vmulsd	(%r15), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	add	%r8, %rbp
	add	%r9, %r15
	dec	%r13
	jnz	.Ltj1k
.Ltj1kd:
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%rax)
	inc	%r11
	cmp	%r12, %r11
	jl	.Ltj1
.Ltnext:
	inc	%r10
	jmp	.Ltrow

.Lstripnext:
	mov	24(%rsp), %rax
	mov	%rax, 16(%rsp)
	cmp	%rsi, %rax
	jl	.Lstrip

	vzeroupper
	add	$64, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	trmm, .-trmm
	.section	.note.GNU-stack,"",@progbits
