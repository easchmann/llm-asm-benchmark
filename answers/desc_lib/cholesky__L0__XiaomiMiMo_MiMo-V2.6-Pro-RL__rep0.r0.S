/*
 * long cholesky(long n, double *A);
 *
 * A is an n x n matrix stored row-major (element (i,j) is A[i*n+j]).
 * It is overwritten in place with the Cholesky factor L of A
 * (lower triangle; A[j*n+j] = L_jj).
 *
 * C reference reproduced:
 *
 *   for (long j = 0; j < n; j++) {
 *       double d = A[j*n + j];
 *       for (long k = 0; k < j; k++)
 *           d -= A[j*n + k] * A[j*n + k];
 *       if (!(d > 0.0))
 *           return j + 1;
 *       d = sqrt(d);
 *       A[j*n + j] = d;
 *       for (long i = j + 1; i < n; i++) {
 *           double s = A[i*n + j];
 *           for (long k = 0; k < j; k++)
 *               s -= A[i*n + k] * A[j*n + k];
 *           A[i*n + j] = s / d;
 *       }
 *   }
 *   return 0;
 *
 * x86-64 System V:  rdi = n , rsi = A , result in rax.
 * AVX (no AVX-512), no function calls, no stack usage.
 *
 * Register map (all caller-saved, nothing to preserve):
 *   rdi  n or &A[i*n+j] scratch      r8   &A[j*n]   (row j pointer)
 *   rsi  A base / ptr scratch         r9   &A[i*n]   (row i pointer)
 *   r10  8*n  (row stride in bytes)   r11  A_end = A + n*(8*n)
 *   rax  j                            rcx  remaining element count
 *   rdx  ptr scratch (row j)          rsi  ptr scratch (row i)
 *   xmm0 scalar sum accumulator       ymm1,ymm2 vector accumulators
 *   xmm10 d                           xmm11 s
 */

	.text
	.globl	cholesky
	.type	cholesky, @function

cholesky:
	movq	%rdi, %r10
	shlq	$3, %r10		/* r10 = 8*n          (row stride) */
	movq	%rdi, %r11
	imulq	%r10, %r11		/* r11 = 8*n*n                   */
	addq	%rsi, %r11		/* r11 = A_end = A + n*(8*n)     */
	xorl	%eax, %eax		/* j = 0                          */
	movq	%rsi, %r8		/* r8  = &A[j*n]                  */

.Lj_loop:				/* ---------- j loop ------------ */
	cmpq	%r11, %r8
	jae	.Ldone			/* j == n -> return 0             */

	leaq	(%r8,%rax,8), %rdi	/* rdi = &A[j*n+j]                */
	vmovsd	(%rdi), %xmm10		/* d = A[j*n+j]                   */

	/* sum = 0; for (k = 0; k < j; k++) sum += A[j*n+k]*A[j*n+k]; */
	vxorpd	%xmm0, %xmm0, %xmm0	/* scalar accumulator             */
	testq	%rax, %rax
	je	.Ld_done		/* j == 0 : no elements to sum    */
	movq	%rax, %rcx		/* rcx = element count            */
	movq	%r8, %rdx		/* rdx = &A[j*n]                  */
	cmpq	$8, %rcx
	jb	.Ld_short		/* fewer than 8 elements          */

	vpxor	%ymm1, %ymm1, %ymm1
	vpxor	%ymm2, %ymm2, %ymm2
.Ld_vec:				/* 8 elements per iteration       */
	vmovupd	(%rdx), %ymm3
	vmovupd	32(%rdx), %ymm4
	vmulpd	%ymm3, %ymm3, %ymm3	/* *itself -> square              */
	vmulpd	%ymm4, %ymm4, %ymm4
	addq	$64, %rdx
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm4, %ymm2, %ymm2
	addq	$-8, %rcx
	cmpq	$8, %rcx
	jae	.Ld_vec

	/* horizontal reduction of ymm1, ymm2 into xmm0 */
	vextractf128	$1, %ymm1, %xmm3
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm3, %xmm1, %xmm1
	vaddpd	%xmm4, %xmm2, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vhaddpd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	testq	%rcx, %rcx
	je	.Ld_done
.Ld_short:				/* tail: 1..7 elements            */
	vmovsd	(%rdx), %xmm3
	vmulsd	%xmm3, %xmm3, %xmm3
	addq	$8, %rdx
	vaddsd	%xmm3, %xmm0, %xmm0
	decq	%rcx
	jne	.Ld_short
.Ld_done:
	vsubsd	%xmm0, %xmm10, %xmm10	/* d -= sum                       */

	/* if (!(d > 0.0)) return j+1;   (also catches NaN) */
	vxorpd	%xmm1, %xmm1, %xmm1
	vucomisd %xmm1, %xmm10
	jbe	.Lfail

	vsqrtsd	%xmm10, %xmm10, %xmm10	/* d = sqrt(d)                    */
	vmovsd	%xmm10, (%rdi)		/* A[j*n+j] = d                   */

	/* ------------ i loop (i = j+1 .. n-1) ------------- */
	leaq	(%r8,%r10), %r9		/* r9 = &A[(j+1)*n]               */
.Li_loop:
	cmpq	%r11, %r9
	jae	.Lnext_j

	leaq	(%r9,%rax,8), %rdi	/* rdi = &A[i*n+j]                */
	vmovsd	(%rdi), %xmm11		/* s = A[i*n+j]                   */

	/* sum = 0; for (k = 0; k < j; k++) sum += A[i*n+k]*A[j*n+k]; */
	vxorpd	%xmm0, %xmm0, %xmm0
	testq	%rax, %rax
	je	.Ls_done		/* j == 0 : nothing to subtract   */
	movq	%rax, %rcx
	movq	%r8, %rdx		/* rdx = &A[j*n]                  */
	movq	%r9, %rsi		/* rsi = &A[i*n]                  */
	cmpq	$8, %rcx
	jb	.Ls_short

	vpxor	%ymm1, %ymm1, %ymm1
	vpxor	%ymm2, %ymm2, %ymm2
.Ls_vec:				/* 8 elements per iteration       */
	vmovupd	(%rdx), %ymm3
	vmovupd	(%rsi), %ymm4
	vmulpd	%ymm4, %ymm3, %ymm3
	vmovupd	32(%rdx), %ymm5
	vmovupd	32(%rsi), %ymm6
	vmulpd	%ymm6, %ymm5, %ymm5
	addq	$64, %rdx
	addq	$64, %rsi
	vaddpd	%ymm3, %ymm1, %ymm1
	vaddpd	%ymm5, %ymm2, %ymm2
	addq	$-8, %rcx
	cmpq	$8, %rcx
	jae	.Ls_vec

	/* horizontal reduction of ymm1, ymm2 into xmm0 */
	vextractf128	$1, %ymm1, %xmm3
	vextractf128	$1, %ymm2, %xmm4
	vaddpd	%xmm3, %xmm1, %xmm1
	vaddpd	%xmm4, %xmm2, %xmm2
	vaddpd	%xmm2, %xmm1, %xmm1
	vhaddpd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	testq	%rcx, %rcx
	je	.Ls_done
.Ls_short:				/* tail: 1..7 elements            */
	vmovsd	(%rdx), %xmm3
	vmovsd	(%rsi), %xmm4
	vmulsd	%xmm4, %xmm3, %xmm3
	addq	$8, %rdx
	addq	$8, %rsi
	vaddsd	%xmm3, %xmm0, %xmm0
	decq	%rcx
	jne	.Ls_short
.Ls_done:
	vsubsd	%xmm0, %xmm11, %xmm11	/* s -= sum                       */
	vdivsd	%xmm10, %xmm11, %xmm11	/* s = s / d                      */
	vmovsd	%xmm11, (%rdi)		/* A[i*n+j] = s / d               */

	addq	%r10, %r9		/* next row i                     */
	jmp	.Li_loop

.Lnext_j:
	addq	%r10, %r8		/* next row j                     */
	incq	%rax			/* j++                            */
	jmp	.Lj_loop

.Lfail:					/* return j + 1                    */
	leaq	1(%rax), %rax
	ret
.Ldone:					/* return 0                        */
	xorl	%eax, %eax
	ret

	.size	cholesky, .-cholesky
	.section	.note.GNU-stack,"",@progbits
