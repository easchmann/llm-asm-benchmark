	.file	"gemm.S"

	.text

	.p2align	4
	.globl	gemm
	.type	gemm, @function

/*
 *	void gemm(long ni, long nj, long nk,
 *	          double alpha, double beta,
 *	          double *C, const double *A, const double *B)
 *
 *	C := alpha * A * B + beta * C       (A: ni x nk, B: nk x nj, C: ni x nj,
 *	                                     all row major)
 *
 * System V AMD64 ABI
 *	%rdi = ni   %rsi = nj   %rdx = nk
 *	%xmm0 = alpha   %xmm1 = beta
 *	%rcx = C   %r8 = A   %r9 = B
 *
 * Implementation
 *	Columns of C are processed in groups of 8, rows in groups of 4.
 *	Micro kernel (4 rows x 8 columns):
 *		ymm0..ymm7    accumulators (row 0..3, column chunk 0/1)
 *		ymm8..ymm11   broadcast A(i,k) of rows 0..3
 *		ymm12         B load temp
 *		ymm15         scratch
 *		ymm13         alpha (broadcast)
 *		ymm14         beta  (broadcast)
 *	Left over columns (width 4/2/1) and left over rows are handled by
 *	1-row kernels, so no memory access ever leaves the matrices.
 *
 * Stack (32 bytes)
 *	 0(%rsp)  rows remaining (scratch)
 *	 8(%rsp)  j offset in bytes (scratch)
 *	16(%rsp)  ni (persistent)
 */

/* ------------------------------------------------------------------ */
/* K4x8:  4 rows x 8 columns tile                                      */
/* in : %r8 = &A[i0][0]      (row 0 of the tile)                       */
/*      %r9 = &C[i0][j0]     (row 0 of the tile)                       */
/*      %rsi= &B[0][j0]                                               */
/*      %r13 = nk   %r14 = 8*nk (A row stride)   %r15 = 8*nj (B/C stride) */
/*      %ymm13 = alpha   %ymm14 = beta                                */
/* out: %r8 += 4*8*nk, %r9 += 4*8*nj   (%rsi preserved)               */
/* clobbers: %rax %rcx %rdx %rdi %r10 %r11, ymm0..ymm12, ymm15        */
/* ------------------------------------------------------------------ */
	.macro	K4x8
	vxorpd	%ymm0 , %ymm0 , %ymm0
	vxorpd	%ymm1 , %ymm1 , %ymm1
	vxorpd	%ymm2 , %ymm2 , %ymm2
	vxorpd	%ymm3 , %ymm3 , %ymm3
	vxorpd	%ymm4 , %ymm4 , %ymm4
	vxorpd	%ymm5 , %ymm5 , %ymm5
	vxorpd	%ymm6 , %ymm6 , %ymm6
	vxorpd	%ymm7 , %ymm7 , %ymm7

	leaq	(%r8,%r14)     , %rdi		/* a1 */
	leaq	(%r8,%r14,2)   , %r10		/* a2 */
	leaq	(%r14,%r14,2)  , %r11		/* 3*Ar */
	addq	%r8            , %r11		/* a3 */
	movq	%r8            , %rax		/* a0 */
	movq	%rsi           , %rdx		/* b  */
	movq	%r13           , %rcx		/* k  */
1:
	vbroadcastsd	(%rax) , %ymm8
	vbroadcastsd	(%rdi) , %ymm9
	vbroadcastsd	(%r10) , %ymm10
	vbroadcastsd	(%r11) , %ymm11

	vmovupd	(%rdx)	, %ymm12		/* b, column chunk 0 */
	vmulpd	%ymm12	, %ymm8	, %ymm15
	vaddpd	%ymm15	, %ymm0	, %ymm0
	vmulpd	%ymm12	, %ymm9	, %ymm15
	vaddpd	%ymm15	, %ymm2	, %ymm2
	vmulpd	%ymm12	, %ymm10, %ymm15
	vaddpd	%ymm15	, %ymm4	, %ymm4
	vmulpd	%ymm12	, %ymm11, %ymm15
	vaddpd	%ymm15	, %ymm6	, %ymm6

	vmovupd	32(%rdx), %ymm12		/* b, column chunk 1 */
	vmulpd	%ymm12	, %ymm8	, %ymm15
	vaddpd	%ymm15	, %ymm1	, %ymm1
	vmulpd	%ymm12	, %ymm9	, %ymm15
	vaddpd	%ymm15	, %ymm3	, %ymm3
	vmulpd	%ymm12	, %ymm10, %ymm15
	vaddpd	%ymm15	, %ymm5	, %ymm5
	vmulpd	%ymm12	, %ymm11, %ymm15
	vaddpd	%ymm15	, %ymm7	, %ymm7

	addq	$8      , %rax
	addq	$8      , %rdi
	addq	$8      , %r10
	addq	$8      , %r11
	addq	%r15    , %rdx
	decq	%rcx
	jnz	1b

	/* C = beta * C + alpha * acc */
	leaq	(%r9,%r15)    , %rdi		/* c1 */
	leaq	(%r9,%r15,2)  , %rdx		/* c2 */
	leaq	(%r15,%r15,2) , %rax		/* 3*Br */
	addq	%r9           , %rax		/* c3 */

	vmovupd	(%r9)	  , %ymm15
	vmulpd	%ymm14	  , %ymm15, %ymm15
	vmulpd	%ymm13	  , %ymm0	, %ymm0
	vaddpd	%ymm15	  , %ymm0	, %ymm0
	vmovupd	%ymm0	  , (%r9)
	vmovupd	32(%r9)	  , %ymm15
	vmulpd	%ymm14	  , %ymm15, %ymm15
	vmulpd	%ymm13	  , %ymm1	, %ymm1
	vaddpd	%ymm15	  , %ymm1	, %ymm1
	vmovupd	%ymm1	  , 32(%r9)

	vmovupd	(%rdi)	  , %ymm15
	vmulpd	%ymm14	  , %ymm15, %ymm15
	vmulpd	%ymm13	  , %ymm2	, %ymm2
	vaddpd	%ymm15	  , %ymm2	, %ymm2
	vmovupd	%ymm2	  , (%rdi)
	vmovupd	32(%rdi)  , %ymm15
	vmulpd	%ymm14	  , %ymm15, %ymm15
	vmulpd	%ymm13	  , %ymm3	, %ymm3
	vaddpd	%ymm15	  , %ymm3	, %ymm3
	vmovupd	%ymm3	  , 32(%rdi)

	vmovupd	(%rdx)	  , %ymm15
	vmulpd	%ymm14	  , %ymm15, %ymm15
	vmulpd	%ymm13	  , %ymm4	, %ymm4
	vaddpd	%ymm15	  , %ymm4	, %ymm4
	vmovupd	%ymm4	  , (%rdx)
	vmovupd	32(%rdx)  , %ymm15
	vmulpd	%ymm14	  , %ymm15, %ymm15
	vmulpd	%ymm13	  , %ymm5	, %ymm5
	vaddpd	%ymm15	  , %ymm5	, %ymm5
	vmovupd	%ymm5	  , 32(%rdx)

	vmovupd	(%rax)	  , %ymm15
	vmulpd	%ymm14	  , %ymm15, %ymm15
	vmulpd	%ymm13	  , %ymm6	, %ymm6
	vaddpd	%ymm15	  , %ymm6	, %ymm6
	vmovupd	%ymm6	  , (%rax)
	vmovupd	32(%rax)  , %ymm15
	vmulpd	%ymm14	  , %ymm15, %ymm15
	vmulpd	%ymm13	  , %ymm7	, %ymm7
	vaddpd	%ymm15	  , %ymm7	, %ymm7
	vmovupd	%ymm7	  , 32(%rax)

	leaq	(%r8,%r14,4)  , %r8		/* next 4 A rows */
	leaq	(%r9,%r15,4)  , %r9		/* next 4 C rows */
	.endm

/* ------------------------------------------------------------------ */
/* K1x8:  1 row x 8 columns                                            */
/* in / out the same way as K4x8, %r8 advances by 8*nk, %r9 by 8*nj    */
/* clobbers: %rdx %rdi ymm0 ymm1 ymm8 ymm12 ymm15 (rax/rcx preserved)  */
/* ------------------------------------------------------------------ */
	.macro	K1x8
	vxorpd	%ymm0 , %ymm0 , %ymm0
	vxorpd	%ymm1 , %ymm1 , %ymm1
	movq	%r13  , %rdx
	movq	%rsi  , %rdi
1:
	vbroadcastsd	(%r8)	, %ymm8
	vmovupd	(%rdi)	, %ymm12
	vmulpd	%ymm12	, %ymm8	, %ymm15
	vaddpd	%ymm15	, %ymm0	, %ymm0
	vmovupd	32(%rdi), %ymm12
	vmulpd	%ymm12	, %ymm8	, %ymm15
	vaddpd	%ymm15	, %ymm1	, %ymm1
	addq	$8	, %r8
	addq	%r15	, %rdi
	decq	%rdx
	jnz	1b

	vmovupd	(%r9)	, %ymm12
	vmulpd	%ymm14	, %ymm12, %ymm12
	vmulpd	%ymm13	, %ymm0	, %ymm0
	vaddpd	%ymm12	, %ymm0	, %ymm0
	vmovupd	%ymm0	, (%r9)
	vmovupd	32(%r9)	, %ymm12
	vmulpd	%ymm14	, %ymm12, %ymm12
	vmulpd	%ymm13	, %ymm1	, %ymm1
	vaddpd	%ymm12	, %ymm1	, %ymm1
	vmovupd	%ymm1	, 32(%r9)
	addq	%r15	, %r9
	.endm

/* ------------------------------------------------------------------ */
/* K1x4:  1 row x 4 columns                                            */
/* ------------------------------------------------------------------ */
	.macro	K1x4
	vxorpd	%ymm0 , %ymm0 , %ymm0
	movq	%r13  , %rdx
	movq	%rsi  , %rdi
1:
	vbroadcastsd	(%r8)	, %ymm8
	vmovupd	(%rdi)	, %ymm12
	vmulpd	%ymm12	, %ymm8	, %ymm15
	vaddpd	%ymm15	, %ymm0	, %ymm0
	addq	$8	, %r8
	addq	%r15	, %rdi
	decq	%rdx
	jnz	1b

	vmovupd	(%r9)	, %ymm12
	vmulpd	%ymm14	, %ymm12, %ymm12
	vmulpd	%ymm13	, %ymm0	, %ymm0
	vaddpd	%ymm12	, %ymm0	, %ymm0
	vmovupd	%ymm0	, (%r9)
	addq	%r15	, %r9
	.endm

/* ------------------------------------------------------------------ */
/* K1x2:  1 row x 2 columns (SSE2 register width)                      */
/* ------------------------------------------------------------------ */
	.macro	K1x2
	vxorpd	%xmm0 , %xmm0 , %xmm0
	movq	%r13  , %rdx
	movq	%rsi  , %rdi
1:
	vmovddup (%r8)	, %xmm8
	vmovupd	(%rdi)	, %xmm12
	vmulpd	%xmm12	, %xmm8	, %xmm15
	vaddpd	%xmm15	, %xmm0	, %xmm0
	addq	$8	, %r8
	addq	%r15	, %rdi
	decq	%rdx
	jnz	1b

	vmovupd	(%r9)	, %xmm12
	vmulpd	%xmm14	, %xmm12, %xmm12
	vmulpd	%xmm13	, %xmm0	, %xmm0
	vaddpd	%xmm12	, %xmm0	, %xmm0
	vmovupd	%xmm0	, (%r9)
	addq	%r15	, %r9
	.endm

/* ------------------------------------------------------------------ */
/* K1x1:  1 row x 1 column                                             */
/* ------------------------------------------------------------------ */
	.macro	K1x1
	vxorpd	%xmm0 , %xmm0 , %xmm0
	movq	%r13  , %rdx
	movq	%rsi  , %rdi
1:
	vmovsd	(%r8)	, %xmm8
	vmovsd	(%rdi)	, %xmm12
	vmulsd	%xmm12	, %xmm8	, %xmm15
	vaddsd	%xmm15	, %xmm0	, %xmm0
	addq	$8	, %r8
	addq	%r15	, %rdi
	decq	%rdx
	jnz	1b

	vmovsd	(%r9)	, %xmm12
	vmulsd	%xmm14	, %xmm12, %xmm12
	vmulsd	%xmm13	, %xmm0	, %xmm0
	vaddsd	%xmm12	, %xmm0	, %xmm0
	vmovsd	%xmm0	, (%r9)
	addq	%r15	, %r9
	.endm

/* ================================================================== */
gemm:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$32, %rsp

	/* ---- save arguments into long lived registers ---- */
	movq	%rdi, 16(%rsp)		/* ni (persistent)          */
	movq	%rdx, %r13		/* nk                       */
	movq	%rdx, %r14
	shlq	$3, %r14		/* Ar = 8*nk                */
	movq	%rsi, %r15
	shlq	$3, %r15		/* Br = 8*nj                */
	movq	%rcx, %r12		/* C base                   */
	movq	%r8 , %rbx		/* A base                   */
	movq	%r9 , %rbp		/* B base                   */

	vbroadcastsd	%xmm0, %ymm13	/* alpha                    */
	vbroadcastsd	%xmm1, %ymm14	/* beta                     */

	/* ================= main loop : 8 columns at a time ========= */
	movq	$0, 8(%rsp)		/* j byte offset            */
.Lcol8_loop:
	movq	%r15, %rax
	subq	8(%rsp), %rax		/* bytes left in each row   */
	cmpq	$64, %rax
	jb	.Lcol_tail

	movq	%rbx, %r8		/* A row pointer            */
	movq	8(%rsp), %rdx
	leaq	(%rbp,%rdx), %rsi	/* B column pointer         */
	movq	%r12, %r9		/* C row pointer            */
	addq	%rdx, %r9

	movq	16(%rsp), %rax
	movq	%rax, (%rsp)		/* rows remaining           */

.Lrow_loop:
	cmpq	$4, (%rsp)
	jb	.Lrow_tail
	K4x8
	subq	$4, (%rsp)
	jmp	.Lrow_loop

.Lrow_tail:
	cmpq	$0, (%rsp)
	je	.Lrow_done
	K1x8
	decq	(%rsp)
	jmp	.Lrow_tail

.Lrow_done:
	addq	$64, 8(%rsp)
	jmp	.Lcol8_loop

	/* ================= tail columns ============================ */
.Lcol_tail:
	movq	8(%rsp), %r11		/* j offset                 */
	movq	%r15, %rax
	subq	%r11, %rax		/* remaining bytes          */
	testq	%rax, %rax
	jz	.Ldone

	/* ---- 4 columns ---- */
	cmpq	$32, %rax
	jb	.Ltail2_entry
	movq	16(%rsp), %rdx
	movq	%rdx, (%rsp)		/* rows left                */
	movq	%rbx, %r8
	movq	8(%rsp), %rdx
	leaq	(%rbp,%rdx), %rsi
	movq	%r12, %r9
	addq	%rdx, %r9
.Ltail4_rows:
	cmpq	$0, (%rsp)
	je	.Ltail4_done
	K1x4
	decq	(%rsp)
	jmp	.Ltail4_rows
.Ltail4_done:
	addq	$32, 8(%rsp)

.Ltail2_entry:
	movq	8(%rsp), %r11
	movq	%r15, %rax
	subq	%r11, %rax
	/* ---- 2 columns ---- */
	cmpq	$16, %rax
	jb	.Ltail1_entry
	movq	16(%rsp), %rdx
	movq	%rdx, (%rsp)
	movq	%rbx, %r8
	movq	8(%rsp), %rdx
	leaq	(%rbp,%rdx), %rsi
	movq	%r12, %r9
	addq	%rdx, %r9
.Ltail2_rows:
	cmpq	$0, (%rsp)
	je	.Ltail2_done
	K1x2
	decq	(%rsp)
	jmp	.Ltail2_rows
.Ltail2_done:
	addq	$16, 8(%rsp)

.Ltail1_entry:
	movq	8(%rsp), %r11
	movq	%r15, %rax
	subq	%r11, %rax
	/* ---- 1 column ---- */
	testq	%rax, %rax
	jz	.Ldone
	movq	16(%rsp), %rdx
	movq	%rdx, (%rsp)
	movq	%rbx, %r8
	movq	8(%rsp), %rdx
	leaq	(%rbp,%rdx), %rsi
	movq	%r12, %r9
	addq	%rdx, %r9
.Ltail1_rows:
	cmpq	$0, (%rsp)
	je	.Ldone
	K1x1
	decq	(%rsp)
	jmp	.Ltail1_rows

	/* ================= epilogue ================================ */
.Ldone:
	vzeroupper
	addq	$32, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	gemm, .-gemm

	.section	.note.GNU-stack,"",@progbits
