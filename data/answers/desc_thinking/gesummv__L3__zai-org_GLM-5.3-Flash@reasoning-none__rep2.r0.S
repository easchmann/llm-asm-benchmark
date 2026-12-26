# gesummv.S
#
# void gesummv(long n, double alpha, double beta,
#              const double *A, const double *B,
#              double *tmp, const double *x, double *y);
#
# Computes:  y[i] = alpha * sum_j A[i*n+j]*x[j]
#                  + beta  * sum_j B[i*n+j]*x[j]
#
# One fused pass per row: the A-row and B-row dot products with x are
# accumulated simultaneously with AVX (two 4-lane ymm accumulators each,
# 8 columns per iteration), a leftover 4-column chunk and a scalar tail
# (up to 3 columns) finish the row.  The 4-lane accumulators are then
# reduced horizontally and y[i] = alpha*dotA + beta*dotB is stored.
# tmp is not needed in this fused formulation and is left untouched.
#
# Register map (System V inputs: rdi=n, xmm0=alpha, xmm1=beta, rsi=A,
#               rdx=B, rcx=tmp, r8=x, r9=y):
#   rbx = n            rcx = row counter       rax = columns remaining
#   rsi = current A row, rdx = current B row, rdi = x base, r9 = &y[i]
#   r10/r11 = A/B row cursors, r8 = x cursor
#   ymm4,ymm5      - A-row accumulators        ymm6,ymm7 - B-row accum.
#   ymm8,ymm9      - A-row loads               ymm10,ymm11 - B-row loads
#   ymm12,ymm13    - x loads (main loop)
#   xmm12,xmm13    - scalar tail accumulators (after main loop)
#   xmm14,xmm15    - tail scratch, xmm2,xmm3 - reduction scratch
#   xmm0 = alpha, xmm1 = beta are preserved throughout.

	.text
	.p2align 4
	.globl gesummv
	.type gesummv, @function
gesummv:
	push %rbx
	mov  %rdi, %rbx                 /* rbx = n */
	mov  %r8, %rdi                  /* rdi = x (base pointer, fixed) */
	mov  %rbx, %rcx                 /* rcx = rows remaining */
.Lrow:
	vxorpd %ymm4, %ymm4, %ymm4      /* accA, 4-lane chunk 0 */
	vxorpd %ymm5, %ymm5, %ymm5      /* accA, 4-lane chunk 1 */
	vxorpd %ymm6, %ymm6, %ymm6      /* accB, 4-lane chunk 0 */
	vxorpd %ymm7, %ymm7, %ymm7      /* accB, 4-lane chunk 1 */
	mov  %rsi, %r10                 /* r10 = A row cursor */
	mov  %rdx, %r11                 /* r11 = B row cursor */
	mov  %rdi, %r8                  /* r8  = x cursor */
	mov  %rbx, %rax                 /* rax = columns remaining */

	/* ---- main loop: 8 columns (two 4-double vectors) ---- */
	jmp  .Lcheck8
	.p2align 4
.Lbody8:
	vmovupd    (%r10), %ymm8        /* A[i][j..j+3]   */
	vmovupd  32(%r10), %ymm9        /* A[i][j+4..j+7] */
	vmovupd    (%r8),  %ymm12       /* x[j..j+3]      */
	vmovupd  32(%r8),  %ymm13       /* x[j+4..j+7]    */
	vmulpd %ymm12, %ymm8, %ymm8
	vmulpd %ymm13, %ymm9, %ymm9
	vaddpd %ymm8, %ymm4, %ymm4
	vaddpd %ymm9, %ymm5, %ymm5
	vmovupd    (%r11), %ymm10       /* B[i][j..j+3]   */
	vmovupd  32(%r11), %ymm11       /* B[i][j+4..j+7] */
	vmulpd %ymm12, %ymm10, %ymm10
	vmulpd %ymm13, %ymm11, %ymm11
	vaddpd %ymm10, %ymm6, %ymm6
	vaddpd %ymm11, %ymm7, %ymm7
	add  $64, %r10
	add  $64, %r11
	add  $64, %r8
	sub  $8, %rax
.Lcheck8:
	cmp  $8, %rax
	jge  .Lbody8

	/* ---- one leftover 4-double chunk ---- */
	cmp  $4, %rax
	jl   .Ltail
	vmovupd (%r10), %ymm8
	vmovupd (%r8),  %ymm12
	vmulpd %ymm12, %ymm8, %ymm8
	vaddpd %ymm8, %ymm4, %ymm4
	vmovupd (%r11), %ymm10
	vmulpd %ymm12, %ymm10, %ymm10
	vaddpd %ymm10, %ymm6, %ymm6
	add  $32, %r10
	add  $32, %r11
	add  $32, %r8
	sub  $4, %rax

	/* ---- scalar tail (0..3 columns) ---- */
.Ltail:
	vxorpd %xmm12, %xmm12, %xmm12   /* scalar accA tail */
	vxorpd %xmm13, %xmm13, %xmm13   /* scalar accB tail */
	test %rax, %rax
	jz   .Lreduce
	.p2align 4
.Ltail_loop:
	vmovsd (%r8), %xmm14            /* x[j]      */
	vmovsd (%r10), %xmm15           /* A[i][j]   */
	vmulpd %xmm14, %xmm15, %xmm15
	vaddpd %xmm15, %xmm12, %xmm12
	vmovsd (%r11), %xmm15           /* B[i][j]   */
	vmulpd %xmm14, %xmm15, %xmm15
	vaddpd %xmm15, %xmm13, %xmm13
	add  $8, %r10
	add  $8, %r11
	add  $8, %r8
	dec  %rax
	jnz  .Ltail_loop

	/* ---- horizontal reduction and store ---- */
.Lreduce:
	vaddpd %ymm5, %ymm4, %ymm4      /* merge the two A-chunk accumulators */
	vaddpd %ymm7, %ymm6, %ymm6      /* merge the two B-chunk accumulators */
	vextractf128 $1, %ymm4, %xmm2
	vaddpd %xmm2, %xmm4, %xmm4
	vhaddpd %xmm4, %xmm4, %xmm2     /* dotA (low lane) */
	vextractf128 $1, %ymm6, %xmm3
	vaddpd %xmm3, %xmm6, %xmm6
	vhaddpd %xmm6, %xmm6, %xmm3     /* dotB (low lane) */
	vaddsd %xmm12, %xmm2, %xmm2     /* + tail columns of A row */
	vaddsd %xmm13, %xmm3, %xmm3     /* + tail columns of B row */
	vmulsd %xmm0, %xmm2, %xmm2      /* alpha * dotA */
	vmulsd %xmm1, %xmm3, %xmm3      /* beta  * dotB */
	vaddsd %xmm3, %xmm2, %xmm2
	vmovsd %xmm2, (%r9)             /* y[i] */
	add  $8, %r9
	lea  (%rsi,%rbx,8), %rsi        /* advance to next row of A */
	lea  (%rdx,%rbx,8), %rdx        /* advance to next row of B */
	dec  %rcx
	jnz  .Lrow

	vzeroupper
	pop  %rbx
	xor  %eax, %eax
	ret
	.size gesummv, .-gesummv
