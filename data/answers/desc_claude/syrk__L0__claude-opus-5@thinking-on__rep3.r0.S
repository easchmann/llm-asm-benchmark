	.text
	.globl	syrk
	.type	syrk, @function

/* ---------------------------------------------------------------
   Stack frame slots (relative to %rsp inside the body):
      0(%rsp)  : C base
      8(%rsp)  : A base
     16(%rsp)  : JB   (j tile size, elements)
     24(%rsp)  : kvlimit (byte offset, end of 4-wide k loop)
     32(%rsp)  : pC_i0  (pointer to C row i)
     40(%rsp)  : kstart  (byte offset)
     48(%rsp)  : kend    (byte offset)
     56(%rsp)  : KB*8    (k block size in bytes)

   Register use in pass 2:
     %rdi = n          %r14 = m*8        %rcx = jb      %rdx = jend
     %rsi = i          %r12 = j          %r13 = jhi
     %rbx = &A[i*m]    %rbp = &A[(i+1)*m]
     %r8..%r11 = &A[(j+t)*m]             %r15 = &C[i*n+j]
     %ymm14 = alpha (broadcast)          %xmm15 = alpha (scalar)
   --------------------------------------------------------------- */

/* C[pc] += alpha * dot( row \pai , row \paj )  over current k block */
	.macro	DOT1	pai, paj, pc
	vxorpd	%ymm0, %ymm0, %ymm0
	movq	40(%rsp), %rax
	cmpq	24(%rsp), %rax
	jae	2f
1:
	vmovupd	(\pai,%rax), %ymm4
	vmulpd	(\paj,%rax), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	addq	$32, %rax
	cmpq	24(%rsp), %rax
	jb	1b
2:
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm1
	vhaddpd	%xmm1, %xmm1, %xmm1
	cmpq	48(%rsp), %rax
	jae	4f
3:
	vmovsd	(\pai,%rax), %xmm2
	vmulsd	(\paj,%rax), %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	addq	$8, %rax
	cmpq	48(%rsp), %rax
	jb	3b
4:
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	(\pc), %xmm1, %xmm1
	vmovsd	%xmm1, (\pc)
	.endm

/* one row i (%rbx), four columns j..j+3 (%r8), C at %r15 */
	.macro	K1X4
	leaq	(%r8,%r14), %r9
	leaq	(%r9,%r14), %r10
	leaq	(%r10,%r14), %r11
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	movq	40(%rsp), %rax
	cmpq	24(%rsp), %rax
	jae	2f
1:
	vmovupd	(%rbx,%rax), %ymm4
	vmulpd	(%r8,%rax), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm0, %ymm0
	vmulpd	(%r9,%rax), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1
	vmulpd	(%r10,%rax), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm2, %ymm2
	vmulpd	(%r11,%rax), %ymm4, %ymm5
	vaddpd	%ymm5, %ymm3, %ymm3
	addq	$32, %rax
	cmpq	24(%rsp), %rax
	jb	1b
2:
	vhaddpd	%ymm1, %ymm0, %ymm6
	vhaddpd	%ymm3, %ymm2, %ymm7
	vperm2f128 $0x20, %ymm7, %ymm6, %ymm8
	vperm2f128 $0x31, %ymm7, %ymm6, %ymm9
	vaddpd	%ymm9, %ymm8, %ymm6
	cmpq	48(%rsp), %rax
	jae	4f
3:
	vmovsd	(%r8,%rax), %xmm7
	vmovhpd	(%r9,%rax), %xmm7, %xmm7
	vmovsd	(%r10,%rax), %xmm8
	vmovhpd	(%r11,%rax), %xmm8, %xmm8
	vinsertf128 $1, %xmm8, %ymm7, %ymm7
	vbroadcastsd (%rbx,%rax), %ymm8
	vmulpd	%ymm8, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm6, %ymm6
	addq	$8, %rax
	cmpq	48(%rsp), %rax
	jb	3b
4:
	vmulpd	%ymm14, %ymm6, %ymm6
	vaddpd	(%r15), %ymm6, %ymm6
	vmovupd	%ymm6, (%r15)
	.endm

/* rows i (%rbx) and i+1 (%rbp), columns j..j+3 (%r8), C at %r15 / %r15+n*8 */
	.macro	K2X4
	leaq	(%r8,%r14), %r9
	leaq	(%r9,%r14), %r10
	leaq	(%r10,%r14), %r11
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7
	movq	40(%rsp), %rax
	cmpq	24(%rsp), %rax
	jae	2f
1:
	vmovupd	(%rbx,%rax), %ymm8
	vmovupd	(%rbp,%rax), %ymm9
	vmovupd	(%r8,%rax), %ymm10
	vmulpd	%ymm10, %ymm8, %ymm11
	vaddpd	%ymm11, %ymm0, %ymm0
	vmulpd	%ymm10, %ymm9, %ymm11
	vaddpd	%ymm11, %ymm4, %ymm4
	vmovupd	(%r9,%rax), %ymm10
	vmulpd	%ymm10, %ymm8, %ymm11
	vaddpd	%ymm11, %ymm1, %ymm1
	vmulpd	%ymm10, %ymm9, %ymm11
	vaddpd	%ymm11, %ymm5, %ymm5
	vmovupd	(%r10,%rax), %ymm10
	vmulpd	%ymm10, %ymm8, %ymm11
	vaddpd	%ymm11, %ymm2, %ymm2
	vmulpd	%ymm10, %ymm9, %ymm11
	vaddpd	%ymm11, %ymm6, %ymm6
	vmovupd	(%r11,%rax), %ymm10
	vmulpd	%ymm10, %ymm8, %ymm11
	vaddpd	%ymm11, %ymm3, %ymm3
	vmulpd	%ymm10, %ymm9, %ymm11
	vaddpd	%ymm11, %ymm7, %ymm7
	addq	$32, %rax
	cmpq	24(%rsp), %rax
	jb	1b
2:
	vhaddpd	%ymm1, %ymm0, %ymm8
	vhaddpd	%ymm3, %ymm2, %ymm9
	vperm2f128 $0x20, %ymm9, %ymm8, %ymm10
	vperm2f128 $0x31, %ymm9, %ymm8, %ymm11
	vaddpd	%ymm11, %ymm10, %ymm12
	vhaddpd	%ymm5, %ymm4, %ymm8
	vhaddpd	%ymm7, %ymm6, %ymm9
	vperm2f128 $0x20, %ymm9, %ymm8, %ymm10
	vperm2f128 $0x31, %ymm9, %ymm8, %ymm11
	vaddpd	%ymm11, %ymm10, %ymm13
	cmpq	48(%rsp), %rax
	jae	4f
3:
	vmovsd	(%r8,%rax), %xmm8
	vmovhpd	(%r9,%rax), %xmm8, %xmm8
	vmovsd	(%r10,%rax), %xmm9
	vmovhpd	(%r11,%rax), %xmm9, %xmm9
	vinsertf128 $1, %xmm9, %ymm8, %ymm8
	vbroadcastsd (%rbx,%rax), %ymm10
	vmulpd	%ymm10, %ymm8, %ymm11
	vaddpd	%ymm11, %ymm12, %ymm12
	vbroadcastsd (%rbp,%rax), %ymm10
	vmulpd	%ymm10, %ymm8, %ymm11
	vaddpd	%ymm11, %ymm13, %ymm13
	addq	$8, %rax
	cmpq	48(%rsp), %rax
	jb	3b
4:
	vmulpd	%ymm14, %ymm12, %ymm12
	vaddpd	(%r15), %ymm12, %ymm12
	vmovupd	%ymm12, (%r15)
	leaq	(%r15,%rdi,8), %rax
	vmulpd	%ymm14, %ymm13, %ymm13
	vaddpd	(%rax), %ymm13, %ymm13
	vmovupd	%ymm13, (%rax)
	.endm

/* ------------------------------------------------------------- */
syrk:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$64, %rsp

	movq	%rdx, 0(%rsp)		/* C base */
	movq	%rcx, 8(%rsp)		/* A base */
	movq	%rsi, %r14
	shlq	$3, %r14		/* m*8 */

	testq	%rdi, %rdi
	jle	.Lret

/* ---------------- pass 1: C[i][0..i] *= beta ---------------- */
	vbroadcastsd %xmm1, %ymm15
	movq	%rdx, %r8		/* row pointer */
	xorq	%r9, %r9		/* i */
.Lsrow:
	leaq	1(%r9), %r10		/* count = i+1 */
	movq	%r8, %r11
.Lsv:
	cmpq	$4, %r10
	jb	.Lstail
	vmulpd	(%r11), %ymm15, %ymm2
	vmovupd	%ymm2, (%r11)
	addq	$32, %r11
	subq	$4, %r10
	jmp	.Lsv
.Lstail:
	testq	%r10, %r10
	jz	.Lsnext
.Lst1:
	vmulsd	(%r11), %xmm1, %xmm2
	vmovsd	%xmm2, (%r11)
	addq	$8, %r11
	decq	%r10
	jnz	.Lst1
.Lsnext:
	leaq	(%r8,%rdi,8), %r8
	incq	%r9
	cmpq	%rdi, %r9
	jb	.Lsrow

/* ---------------- pass 2 setup ---------------- */
	vbroadcastsd %xmm0, %ymm14	/* alpha vector */
	vmovapd	%xmm0, %xmm15		/* alpha scalar */

	/* choose k block (KB) and j tile (JB) */
	cmpq	$1024, %rsi
	jbe	.Lsmallm
	movq	$1024, %r9		/* KB = 1024 */
	movq	$16, %r10		/* JB = 16   */
	jmp	.Lblkdone
.Lsmallm:
	movq	%rsi, %r9		/* KB = m */
	movq	$16384, %rax
	xorq	%rdx, %rdx
	divq	%rsi			/* 16384/m  -> ~128KB tile */
	cmpq	$64, %rax
	jbe	.Lbc1
	movq	$64, %rax
.Lbc1:
	andq	$-4, %rax
	cmpq	$4, %rax
	jae	.Lbc2
	movq	$4, %rax
.Lbc2:
	movq	%rax, %r10
.Lblkdone:
	movq	%r10, 16(%rsp)		/* JB */
	shlq	$3, %r9
	movq	%r9, 56(%rsp)		/* KB*8 */
	movq	$0, 40(%rsp)		/* kstart = 0 */

/* ---------------- k blocks ---------------- */
.Lkloop:
	movq	40(%rsp), %rax
	addq	56(%rsp), %rax
	cmpq	%r14, %rax
	jbe	.Lkb1
	movq	%r14, %rax
.Lkb1:
	movq	%rax, 48(%rsp)		/* kend  */
	andq	$-32, %rax
	movq	%rax, 24(%rsp)		/* kvlimit */

	xorq	%rcx, %rcx		/* jb = 0 */
/* ---------------- j tiles ---------------- */
.Ltile:
	movq	%rcx, %rdx
	addq	16(%rsp), %rdx
	cmpq	%rdi, %rdx
	jbe	.LC1
	movq	%rdi, %rdx		/* jend = min(jb+JB, n) */
.LC1:
	movq	%rcx, %rsi		/* i = jb */
	movq	%rsi, %rax
	imulq	%r14, %rax
	addq	8(%rsp), %rax
	movq	%rax, %rbx		/* &A[i*m] */
	movq	%rsi, %rax
	imulq	%rdi, %rax
	shlq	$3, %rax
	addq	0(%rsp), %rax
	movq	%rax, 32(%rsp)		/* &C[i*n] */

.Lirow:
	leaq	1(%rsi), %rax
	cmpq	%rdi, %rax
	jae	.Lsingle		/* i+1 >= n -> single row */

	movq	%rax, %r13		/* jhi = min(jend, i+1) */
	cmpq	%rdx, %r13
	jbe	.LC2
	movq	%rdx, %r13
.LC2:
	movq	%rcx, %r12		/* j = jb */
	movq	%r12, %rax
	imulq	%r14, %rax
	addq	8(%rsp), %rax
	movq	%rax, %r8		/* &A[j*m] */
	movq	32(%rsp), %rax
	leaq	(%rax,%r12,8), %r15	/* &C[i*n+j] */
	leaq	(%rbx,%r14), %rbp	/* &A[(i+1)*m] */
.Lpj4:
	leaq	4(%r12), %rax
	cmpq	%r13, %rax
	ja	.Lpjt
	K2X4
	addq	$4, %r12
	leaq	(%r8,%r14,4), %r8
	addq	$32, %r15
	jmp	.Lpj4
.Lpjt:
	cmpq	%r13, %r12
	jae	.Lpextra
	DOT1	%rbx, %r8, %r15
	leaq	(%r15,%rdi,8), %r9
	DOT1	%rbp, %r8, %r9
	incq	%r12
	addq	%r14, %r8
	addq	$8, %r15
	jmp	.Lpjt
.Lpextra:
	leaq	1(%rsi), %rax		/* row i+1 may need j = i+1 */
	cmpq	%rdx, %rax
	jae	.Lpdone
	leaq	(%r15,%rdi,8), %r9
	DOT1	%rbp, %r8, %r9
.Lpdone:
	addq	$2, %rsi
	leaq	(%rbx,%r14,2), %rbx
	movq	32(%rsp), %rax
	leaq	(%rax,%rdi,8), %rax
	leaq	(%rax,%rdi,8), %rax
	movq	%rax, 32(%rsp)
	cmpq	%rdi, %rsi
	jb	.Lirow
	jmp	.Lnexttile

.Lsingle:
	leaq	1(%rsi), %r13
	cmpq	%rdx, %r13
	jbe	.LC3
	movq	%rdx, %r13
.LC3:
	movq	%rcx, %r12
	movq	%r12, %rax
	imulq	%r14, %rax
	addq	8(%rsp), %rax
	movq	%rax, %r8
	movq	32(%rsp), %rax
	leaq	(%rax,%r12,8), %r15
.Lsj4:
	leaq	4(%r12), %rax
	cmpq	%r13, %rax
	ja	.Lsjt
	K1X4
	addq	$4, %r12
	leaq	(%r8,%r14,4), %r8
	addq	$32, %r15
	jmp	.Lsj4
.Lsjt:
	cmpq	%r13, %r12
	jae	.Lnexttile
	DOT1	%rbx, %r8, %r15
	incq	%r12
	addq	%r14, %r8
	addq	$8, %r15
	jmp	.Lsjt

.Lnexttile:
	movq	16(%rsp), %rax
	addq	%rax, %rcx
	cmpq	%rdi, %rcx
	jb	.Ltile

	movq	48(%rsp), %rax
	movq	%rax, 40(%rsp)
	cmpq	%r14, %rax
	jb	.Lkloop

.Lret:
	vzeroupper
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	syrk, .-syrk
	.section	.note.GNU-stack,"",@progbits
