	.text
	.globl gemm
	.p2align 4

/*
 * void gemm(long ni, long nj, long nk, double alpha, double beta,
 *           double *C, const double *A, const double *B)
 *
 * System V x86-64 calling convention:
 *   %rdi = ni
 *   %rsi = nj
 *   %rdx = nk
 *   %rcx / %xmm0 = alpha
 *   %r8  / %xmm1 = beta
 *   %r9  = C
 *   [rsp+8] = A
 *   [rsp+16] = B
 */

gemm:
	pushq   %rbx
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r10
	pushq   %r11
	pushq   %r12      /* extra space, we'll use %r12 for A pointer */
	pushq   %r12      /* actually just need one extra; let's restructure */

	/* Actually, let's be cleaner with stack */
	/* Pop the last two pushes we just did, and restructure */
	popq    %r12
	popq    %r12

	/* 
	 * We have 8 pushes: rbx, rbp, r12-r15, r10, r11 = 8 pushes, 64 bytes
	 * After 8 pushes, A is at [rsp+8], B is at [rsp+16]
	 */
	movq    8(%rsp), %r12       /* A pointer */
	movq    16(%rsp), %rbp      /* B pointer */

	/* Load loop bounds */
	movq    %rdi, %r13          /* ni */
	movq    %rsi, %r14          /* nj */
	movq    %rdx, %r15          /* nk */

	/* Load scalars */
	movsd   %xmm0, %xmm12       /* alpha */
	movsd   %xmm1, %xmm13       /* beta  */

	/* Broadcast alpha and beta to all 4 lanes for vector ops */
	vmovddup %xmm12, %ymm12     /* alpha in all 4 lanes */
	vmovddup %xmm13, %ymm13     /* beta in all 4 lanes */

	/* i = 0 */
	xorq    %r10, %r10

.Li_loop:
	cmpq    %r13, %r10
	jge     .Lend_i

	/* Pointers for current row i */
	/* c_row = C + i * nj * 8 */
	movq    %r10, %rax
	imulq   %r14, %rax
	salq    $3, %rax
	leaq    (%r9, %rax), %r8    /* %r8 = pointer to C[i][0] */

	/* a_row = A + i * nk * 8 */
	movq    %r10, %rax
	imulq   %r15, %rax
	salq    $3, %rax
	leaq    (%r12, %rax), %rbx  /* %rbx = pointer to A[i][0] */

	/* ---- Scale row i of C by beta ---- */
	movq    %r14, %r11          /* r11 = nj, for vector loop */
	leaq    (%r8), %rax         /* %rax = pointer to C[i][0] */

.Lbeta_vec_loop:
	cmpq    $4, %r11
	jl      .Lbeta_tail
	vmovupd (%rax), %ymm0
	vmulpd  %ymm13, %ymm0, %ymm0
	vmovupd %ymm0, (%rax)
	addq    $32, %rax           /* advance 4 doubles = 32 bytes */
	subq    $4, %r11
	jmp     .Lbeta_vec_loop

.Lbeta_tail:
	testq   %r11, %r11
	je      .Lk_start
	/* r11 is 1, 2, or 3 */
	xorq    %rax, %rax          /* temp counter, reuse rax */
.Lbeta_scalar_tail:
	cmpq    %r11, %rax
	jge     .Lk_start
	movsd   (%r8), %xmm0
	mulsd   %xmm13, %xmm0
	movsd   %xmm0, (%r8)
	addq    $8, %r8
	incq    %rax
	jmp     .Lbeta_scalar_tail

.Lk_start:
	/* k = 0 */
	xorq    %r11, %r11

.Lk_loop:
	cmpq    %r15, %r11
	jge     .Lnext_i

	/* a_ik = A[i][k], where %rbx points to A[i][0] */
	/* A[i][k] is at %rbx + k * 8 */
	leaq    (%rbx, %r11, 8), %rax   /* pointer to A[i][k] */
	movsd   (%rax), %xmm14          /* a_ik */

	/* Broadcast a_ik to all 4 lanes */
	vmovddup %xmm14, %ymm14

	/* Compute alpha * a_ik broadcast to ymm */
	vmulpd  %ymm12, %ymm14, %ymm14  /* ymm14 = alpha * a_ik */

	/* Now inner j loop: for each j in 0..nj-1:
	 *   C[i][j] += ymm14 * B[k][j]
	 * B row k starts at B + k * nj
	 */
	movq    %r11, %rax
	imulq   %r14, %rax
	salq    $3, %rax
	leaq    (%rbp, %rax), %r15      /* %r15 = pointer to B[k][0] */

	movq    %r14, %r10              /* r10 = nj */
	leaq    (%r8), %r11             /* r11 = pointer to C[i][j], j=0 */

.Lj_vec_loop:
	cmpq    $4, %r10
	jl      .Lj_tail
	vmovupd (%r15), %ymm0           /* load 4 B values */
	vmulpd  %ymm14, %ymm0, %ymm0   /* ymm0 = (alpha*a_ik) * B[k][j..j+3] */
	vmovupd (%r11), %ymm1           /* load 4 C values */
	vaddpd  %ymm0, %ymm1, %ymm1    /* ymm1 = C + product */
	vmovupd %ymm1, (%r11)          /* store back */
	addq    $32, %r15              /* advance B pointer by 32 bytes */
	addq    $32, %r11              /* advance C pointer by 32 bytes */
	subq    $4, %r10
	jmp     .Lj_vec_loop

.Lj_tail:
	testq   %r10, %r10
	je      .Lk_done
	/* r10 is 1, 2, or 3 remaining elements */
	movq    %r10, %rax             /* rax = counter for tail */
.Lj_scalar_tail:
	testq   %rax, %rax
	jle     .Lk_done
	movsd   (%r15), %xmm0           /* B[k][j] */
	mulsd   %xmm14, %xmm0           /* a_ik * B */
	mulsd   %xmm12, %xmm0           /* alpha * a_ik * B */
	movsd   (%r11), %xmm1           /* C[i][j] */
	addsd   %xmm0, %xmm1
	movsd   %xmm1, (%r11)
	addq    $8, %r15
	addq    $8, %r11
	decq    %rax
	jmp     .Lj_scalar_tail

.Lk_done:
	incq    %r11
	jmp     .Lk_loop

.Lnext_i:
	incq    %r10
	jmp     .Li_loop

.Lend_i:
	vzeroupper
	popq    %r11
	popq    %r10
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	popq    %rbx
	ret
