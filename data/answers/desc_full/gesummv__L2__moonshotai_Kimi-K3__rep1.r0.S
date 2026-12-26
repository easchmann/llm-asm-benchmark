	.text
	.globl	gesummv
	.type	gesummv, @function
/* void gesummv(long n, double alpha, double beta,
		  const double *A, const double *B,
		  double *tmp, const double *x, double *y)
   rdi = n, xmm0 = alpha, xmm1 = beta,
   rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y */
gesummv:
	pushq	%rbx
	vbroadcastsd %xmm0, %ymm2	/* alpha in all lanes   */
	vbroadcastsd %xmm1, %ymm3	/* beta  in all lanes   */
	movq	%rsi, %r10		/* r10 = row ptr into A */
	movq	%rdx, %r11		/* r11 = row ptr into B */
	leaq	(,%rdi,8), %rdx		/* row stride = 8*n     */
	movq	%rdi, %rbx
	andq	$-4, %rbx		/* n4 = n & -4          */
	xorl	%esi, %esi		/* i = 0                */
.Lrow:
	vxorpd	%ymm4, %ymm4, %ymm4	/* acc for A row        */
	vxorpd	%ymm5, %ymm5, %ymm5	/* acc for B row        */
	xorl	%eax, %eax		/* j = 0                */
.Lvec:
	cmpq	%rbx, %rax
	jae	.Lvecdone
	vmovupd	(%r10,%rax,8), %ymm6
	vmulpd	(%r8,%rax,8), %ymm6, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4
	vmovupd	(%r11,%rax,8), %ymm7
	vmulpd	(%r8,%rax,8), %ymm7, %ymm7
	vaddpd	%ymm7, %ymm5, %ymm5
	addq	$4, %rax
	jmp	.Lvec
.Lvecdone:
	vextractf128 $1, %ymm4, %xmm6	/* reduce ymm4 -> xmm4  */
	vaddpd	%xmm6, %xmm4, %xmm4
	vunpckhpd %xmm4, %xmm4, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4
	vextractf128 $1, %ymm5, %xmm7	/* reduce ymm5 -> xmm5  */
	vaddpd	%xmm7, %xmm5, %xmm5
	vunpckhpd %xmm5, %xmm5, %xmm7
	vaddsd	%xmm7, %xmm5, %xmm5
.Lscalar:
	cmpq	%rdi, %rax
	jae	.Lscdone
	vmovsd	(%r10,%rax,8), %xmm6
	vmulsd	(%r8,%rax,8), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4
	vmovsd	(%r11,%rax,8), %xmm7
	vmulsd	(%r8,%rax,8), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm5, %xmm5
	addq	$1, %rax
	jmp	.Lscalar
.Lscdone:
	vmovsd	%xmm4, (%rcx,%rsi,8)	/* tmp[i] = (A*x)_i     */
	vmulsd	%xmm2, %xmm4, %xmm6	/* alpha * tmp[i]       */
	vmulsd	%xmm3, %xmm5, %xmm7	/* beta * (B*x)_i       */
	vaddsd	%xmm7, %xmm6, %xmm6
	vmovsd	%xmm6, (%r9,%rsi,8)	/* y[i]                 */
	addq	%rdx, %r10		/* next row of A        */
	addq	%rdx, %r11		/* next row of B        */
	addq	$1, %rsi
	cmpq	%rdi, %rsi
	jb	.Lrow
	vzeroupper
	popq	%rbx
	ret
	.size	gesummv, .-gesummv
	.section	.note.GNU-stack,"",@progbits
