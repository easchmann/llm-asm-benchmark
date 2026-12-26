/* mm3: three chained row-major matrix multiplications
 *   E = A*B   (ni x nk  *  nk x nj)
 *   F = C*D   (nj x nm  *  nm x nl)
 *   G = E*F   (ni x nj  *  nj x nl)
 *
 * x86-64 SysV, AVX + AVX2/FMA (no AVX-512).
 */

	.text
	.globl	mm3
	.type	mm3,@function

/* ---------------------------------------------------------------
 * Kernel register convention (one generic GEMM):
 *   rdi = rows remaining (i)        rdx = K
 *   rbx = A row-block pointer       r12 = C row-block pointer
 *   r13 = B base                    r14 = ldb bytes (= ldc bytes)
 *   r15 = lda bytes                 rsi = 3*ldb bytes
 *   r8  = 3*lda bytes
 *   r9  = current j byte offset     r10 = columns left in panel
 *   rax, rcx, r11 = scratch
 * Stack slots (relative to %rsp):
 *   0..143 : 3 parameter records (M,N,K,A,B,C) of 48 bytes
 *   144    : multiply index
 *   152    : N
 *   160    : panel byte offset
 *   168    : panel width (elements)
 *   176    : A base      184 : C base      192 : M
 * --------------------------------------------------------------- */

/* rows: 1 or 4 ; vecs: 1 or 2 (4 or 8 columns) ; masked: 0 or 1 */
	.macro	KBLOCK rows, vecs, masked
	vxorpd	%ymm0, %ymm0, %ymm0
.if \vecs == 2
	vxorpd	%ymm1, %ymm1, %ymm1
.endif
.if \rows == 4
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm6, %ymm6, %ymm6
.if \vecs == 2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm7, %ymm7, %ymm7
.endif
.endif
	mov	%rbx, %rax		/* A + i*lda            */
	lea	(%r13,%r9), %r11	/* B + j                */
	mov	%rdx, %rcx		/* k counter            */
1:
.if \masked
	vmaskmovpd	(%r11), %ymm15, %ymm8
.else
	vmovupd	(%r11), %ymm8
.if \vecs == 2
	vmovupd	32(%r11), %ymm9
.endif
.endif
	vbroadcastsd	(%rax), %ymm10
.if \rows == 4
	vbroadcastsd	(%rax,%r15), %ymm11
	vbroadcastsd	(%rax,%r15,2), %ymm12
	vbroadcastsd	(%rax,%r8), %ymm13
.endif
	vfmadd231pd	%ymm8, %ymm10, %ymm0
.if \vecs == 2
	vfmadd231pd	%ymm9, %ymm10, %ymm1
.endif
.if \rows == 4
	vfmadd231pd	%ymm8, %ymm11, %ymm2
	vfmadd231pd	%ymm8, %ymm12, %ymm4
	vfmadd231pd	%ymm8, %ymm13, %ymm6
.if \vecs == 2
	vfmadd231pd	%ymm9, %ymm11, %ymm3
	vfmadd231pd	%ymm9, %ymm12, %ymm5
	vfmadd231pd	%ymm9, %ymm13, %ymm7
.endif
.endif
	add	$8, %rax
	add	%r14, %r11
	dec	%rcx
	jne	1b

	lea	(%r12,%r9), %r11	/* C + i*ldc + j */
.if \masked
	vmaskmovpd	%ymm0, %ymm15, (%r11)
.if \rows == 4
	vmaskmovpd	%ymm2, %ymm15, (%r11,%r14)
	vmaskmovpd	%ymm4, %ymm15, (%r11,%r14,2)
	vmaskmovpd	%ymm6, %ymm15, (%r11,%rsi)
.endif
.else
	vmovupd	%ymm0, (%r11)
.if \vecs == 2
	vmovupd	%ymm1, 32(%r11)
.endif
.if \rows == 4
	vmovupd	%ymm2, (%r11,%r14)
	vmovupd	%ymm4, (%r11,%r14,2)
	vmovupd	%ymm6, (%r11,%rsi)
.if \vecs == 2
	vmovupd	%ymm3, 32(%r11,%r14)
	vmovupd	%ymm5, 32(%r11,%r14,2)
	vmovupd	%ymm7, 32(%r11,%rsi)
.endif
.endif
.endif
	.endm

/* ------------------------------------------------------------------ */
mm3:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$208, %rsp

/* args: rdi=ni rsi=nj rdx=nk rcx=nl r8=nm r9=E
 *       16(%rbp)=A 24(%rbp)=B 32(%rbp)=F 40(%rbp)=C 48(%rbp)=D 56(%rbp)=G */

	/* record 0: E = A*B  (M=ni N=nj K=nk) */
	mov	%rdi, 0(%rsp)
	mov	%rsi, 8(%rsp)
	mov	%rdx, 16(%rsp)
	mov	16(%rbp), %rax
	mov	%rax, 24(%rsp)
	mov	24(%rbp), %rax
	mov	%rax, 32(%rsp)
	mov	%r9, 40(%rsp)

	/* record 1: F = C*D  (M=nj N=nl K=nm) */
	mov	%rsi, 48(%rsp)
	mov	%rcx, 56(%rsp)
	mov	%r8, 64(%rsp)
	mov	40(%rbp), %rax
	mov	%rax, 72(%rsp)
	mov	48(%rbp), %rax
	mov	%rax, 80(%rsp)
	mov	32(%rbp), %rax
	mov	%rax, 88(%rsp)

	/* record 2: G = E*F  (M=ni N=nl K=nj) */
	mov	%rdi, 96(%rsp)
	mov	%rcx, 104(%rsp)
	mov	%rsi, 112(%rsp)
	mov	%r9, 120(%rsp)
	mov	32(%rbp), %rax
	mov	%rax, 128(%rsp)
	mov	56(%rbp), %rax
	mov	%rax, 136(%rsp)

	movq	$0, 144(%rsp)

.Lnext_mul:
	mov	144(%rsp), %rax
	cmp	$3, %rax
	jae	.Ldone
	imul	$48, %rax, %rax
	lea	(%rsp,%rax), %r11
	mov	0(%r11), %rdi		/* M */
	mov	8(%r11), %r10		/* N */
	mov	16(%r11), %rdx		/* K */
	mov	24(%r11), %rbx		/* A */
	mov	32(%r11), %r13		/* B */
	mov	40(%r11), %r12		/* C */
	mov	%r10, 152(%rsp)
	mov	%rbx, 176(%rsp)
	mov	%r12, 184(%rsp)
	mov	%rdi, 192(%rsp)
	mov	%r10, %r14
	shl	$3, %r14		/* ldb = ldc = N*8 */
	lea	(%r14,%r14,2), %rsi	/* 3*ldb */
	mov	%rdx, %r15
	shl	$3, %r15		/* lda = K*8 */
	lea	(%r15,%r15,2), %r8	/* 3*lda */
	movq	$0, 160(%rsp)		/* panel offset */

/* ---- loop over column panels (128 columns each) ---- */
.Lpanel:
	mov	152(%rsp), %rax
	mov	160(%rsp), %rcx
	shr	$3, %rcx
	sub	%rcx, %rax		/* columns remaining */
	cmp	$128, %rax
	jle	1f
	mov	$128, %rax
1:	mov	%rax, 168(%rsp)		/* panel width */
	mov	176(%rsp), %rbx
	mov	184(%rsp), %r12
	mov	192(%rsp), %rdi

/* ---- 4 rows at a time ---- */
.Li4:
	cmp	$4, %rdi
	jl	.Li1
	mov	160(%rsp), %r9
	mov	168(%rsp), %r10
.Lj8_4:
	cmp	$8, %r10
	jl	.Lj4_4
	KBLOCK	4, 2, 0
	add	$64, %r9
	sub	$8, %r10
	jmp	.Lj8_4
.Lj4_4:
	cmp	$4, %r10
	jl	.Ljt_4
	KBLOCK	4, 1, 0
	add	$32, %r9
	sub	$4, %r10
.Ljt_4:
	test	%r10, %r10
	je	.Li4_adv
	mov	$3, %rax
	sub	%r10, %rax
	shl	$3, %rax
	lea	.Lmasks(%rip), %rcx
	vmovupd	(%rcx,%rax), %ymm15
	KBLOCK	4, 1, 1
.Li4_adv:
	lea	(%rbx,%r15,4), %rbx
	lea	(%r12,%r14,4), %r12
	sub	$4, %rdi
	jmp	.Li4

/* ---- remaining single rows ---- */
.Li1:
	test	%rdi, %rdi
	je	.Lpanel_adv
	mov	160(%rsp), %r9
	mov	168(%rsp), %r10
.Lj8_1:
	cmp	$8, %r10
	jl	.Lj4_1
	KBLOCK	1, 2, 0
	add	$64, %r9
	sub	$8, %r10
	jmp	.Lj8_1
.Lj4_1:
	cmp	$4, %r10
	jl	.Ljt_1
	KBLOCK	1, 1, 0
	add	$32, %r9
	sub	$4, %r10
.Ljt_1:
	test	%r10, %r10
	je	.Li1_adv
	mov	$3, %rax
	sub	%r10, %rax
	shl	$3, %rax
	lea	.Lmasks(%rip), %rcx
	vmovupd	(%rcx,%rax), %ymm15
	KBLOCK	1, 1, 1
.Li1_adv:
	add	%r15, %rbx
	add	%r14, %r12
	dec	%rdi
	jne	.Li1

.Lpanel_adv:
	mov	168(%rsp), %rax
	shl	$3, %rax
	add	%rax, 160(%rsp)
	mov	160(%rsp), %rax
	shr	$3, %rax
	cmp	152(%rsp), %rax
	jb	.Lpanel

	incq	144(%rsp)
	jmp	.Lnext_mul

.Ldone:
	vzeroupper
	add	$208, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	mm3, .-mm3

	.section	.rodata
	.align	32
.Lmasks:
	.quad	-1, -1, -1, 0, 0, 0, 0

	.section	.note.GNU-stack,"",@progbits
