/* gemm: C = beta * C + alpha * (A * B), all row-major.
   Logos: ni x nk (A), nk x nj (B), ni x nj (C).
   System V ABI: rdi=ni, rsi=nj, rdx=nk, xmm0=alpha, xmm1=beta,
                 rcx=C, r8=A, r9=B.                              */

	.file	"gemm.S"
	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	pushq	%rbx			/* callee-saved register used below */

	/* rbx = nj & -4 : number of columns processed with 256-bit vectors */
	movq	%rsi, %rbx
	andq	$-4, %rbx

	/* ymm5 = beta in all four lanes (xmm1 itself is left untouched) */
	vbroadcastsd %xmm1, %ymm5

.Lrow:
	/* ---------------- C[i][*] := beta * C[i][*] ---------------- */
	xorl	%eax, %eax
	testq	%rbx, %rbx
	je	.Lscale_tail
.Lscale_vec:
	vmovupd	(%rcx,%rax,8), %ymm3
	vmulpd	%ymm5, %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	cmpq	%rbx, %rax
	jl	.Lscale_vec
.Lscale_tail:
	cmpq	%rsi, %rax
	jge	.Lscale_done
.Lscale_sloop:
	vmovsd	(%rcx,%rax,8), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	addq	$1, %rax
	cmpq	%rsi, %rax
	jl	.Lscale_sloop
.Lscale_done:

	/* ------- C[i][*] += alpha * A[i][k] * B[k][*], k = 0..nk-1 ------- */
	movq	%rdx, %r11		/* k counter */
	movq	%r9, %r10		/* r10 = row k of B */
	testq	%r11, %r11
	je	.Lkdone
.Lkloop:
	vmulsd	(%r8), %xmm0, %xmm4	/* xmm4 = alpha * A[i][k] */
	vbroadcastsd %xmm4, %ymm2	/* ymm2 = s in all four lanes */
	addq	$8, %r8			/* next element of row i of A */

	xorl	%eax, %eax
	testq	%rbx, %rbx
	je	.Lacc_tail
.Lacc_vec:
	vmovupd	(%r10,%rax,8), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm3	/* s * B[k][j..j+3] */
	vaddpd	(%rcx,%rax,8), %ymm3, %ymm3
	vmovupd	%ymm3, (%rcx,%rax,8)
	addq	$4, %rax
	cmpq	%rbx, %rax
	jl	.Lacc_vec
.Lacc_tail:
	cmpq	%rsi, %rax
	jge	.Lacc_done
.Lacc_sloop:
	vmovsd	(%r10,%rax,8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	(%rcx,%rax,8), %xmm3, %xmm3
	vmovsd	%xmm3, (%rcx,%rax,8)
	addq	$1, %rax
	cmpq	%rsi, %rax
	jl	.Lacc_sloop
.Lacc_done:
	leaq	(%r10,%rsi,8), %r10	/* next row of B */
	decq	%r11
	jne	.Lkloop
.Lkdone:

	/* ---------------- next row of C and of A ---------------- */
	leaq	(%rcx,%rsi,8), %rcx
	decq	%rdi
	jne	.Lrow

	vzeroupper
	popq	%rbx
	ret

	.size	gemm, .-gemm
	.section	.note.GNU-stack,"",@progbits
