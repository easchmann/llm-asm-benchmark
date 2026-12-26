	.text
	.globl	sort8
	.type	sort8, @function

/* vector compare-exchange: lo/hi hold 4 groups' element i/j.
   mn is the currently-free register; it receives the min, and the
   old lo register becomes free for the next stage.  ymm9 = mask. */
.macro	VCE lo, hi, mn
	vpcmpgtq	\hi, \lo, %ymm9		/* mask = (lo > hi) */
	vpblendvb	%ymm9, \hi, \lo, \mn	/* mn = min(lo,hi)  */
	vpblendvb	%ymm9, \lo, \hi, \hi	/* hi = max(lo,hi)  */
.endm

/* scalar compare-exchange, rbp = scratch */
.macro	SCE a, b
	movq	\a, %rbp
	cmpq	\b, \a
	cmovg	\b, \a
	cmovg	%rbp, \b
.endm

sort8:
	pushq	%rbx
	pushq	%rbp

	movq	%rdi, %rcx
	shrq	$5, %rcx		/* # of 4-group (32 element) blocks */
	shrq	$3, %rdi
	andq	$3, %rdi		/* # of leftover single groups (0..3) */
	testq	%rcx, %rcx
	je	.Lrem

	.p2align 4
.Lblk:
/* ---- load + transpose elements 0..3 of groups 0..3 ---- */
	vmovdqu		  0(%rsi), %ymm0
	vmovdqu		 64(%rsi), %ymm1
	vmovdqu		128(%rsi), %ymm2
	vmovdqu		192(%rsi), %ymm3
	vpunpcklqdq	%ymm1, %ymm0, %ymm4
	vpunpckhqdq	%ymm1, %ymm0, %ymm5
	vpunpcklqdq	%ymm3, %ymm2, %ymm6
	vpunpckhqdq	%ymm3, %ymm2, %ymm7
	vperm2i128	$0x20, %ymm6, %ymm4, %ymm0	/* e0 */
	vperm2i128	$0x20, %ymm7, %ymm5, %ymm1	/* e1 */
	vperm2i128	$0x31, %ymm6, %ymm4, %ymm2	/* e2 */
	vperm2i128	$0x31, %ymm7, %ymm5, %ymm3	/* e3 */
/* ---- load + transpose elements 4..7 of groups 0..3 ---- */
	vmovdqu		 32(%rsi), %ymm4
	vmovdqu		 96(%rsi), %ymm5
	vmovdqu		160(%rsi), %ymm6
	vmovdqu		224(%rsi), %ymm7
	vpunpcklqdq	%ymm5, %ymm4, %ymm8
	vpunpckhqdq	%ymm5, %ymm4, %ymm9
	vpunpcklqdq	%ymm7, %ymm6, %ymm10
	vpunpckhqdq	%ymm7, %ymm6, %ymm11
	vperm2i128	$0x20, %ymm10, %ymm8, %ymm4	/* e4 */
	vperm2i128	$0x20, %ymm11, %ymm9, %ymm5	/* e5 */
	vperm2i128	$0x31, %ymm10, %ymm8, %ymm6	/* e6 */
	vperm2i128	$0x31, %ymm11, %ymm9, %ymm7	/* e7 */

/* ---- 19-stage network; comments give the logical pair ---- */
	VCE	%ymm0, %ymm1, %ymm8	/* 0,1 */
	VCE	%ymm2, %ymm3, %ymm0	/* 2,3 */
	VCE	%ymm4, %ymm5, %ymm2	/* 4,5 */
	VCE	%ymm6, %ymm7, %ymm4	/* 6,7 */
	VCE	%ymm8, %ymm0, %ymm6	/* 0,2 */
	VCE	%ymm1, %ymm3, %ymm8	/* 1,3 */
	VCE	%ymm2, %ymm4, %ymm1	/* 4,6 */
	VCE	%ymm5, %ymm7, %ymm2	/* 5,7 */
	VCE	%ymm8, %ymm0, %ymm5	/* 1,2 */
	VCE	%ymm2, %ymm4, %ymm8	/* 5,6 */
	VCE	%ymm6, %ymm1, %ymm2	/* 0,4 */
	VCE	%ymm3, %ymm7, %ymm6	/* 3,7 */
	VCE	%ymm5, %ymm8, %ymm3	/* 1,5 */
	VCE	%ymm0, %ymm4, %ymm5	/* 2,6 */
	VCE	%ymm3, %ymm1, %ymm0	/* 1,4 */
	VCE	%ymm6, %ymm4, %ymm3	/* 3,6 */
	VCE	%ymm5, %ymm1, %ymm6	/* 2,4 */
	VCE	%ymm3, %ymm8, %ymm5	/* 3,5 */
	VCE	%ymm5, %ymm1, %ymm3	/* 3,4 */
/* now: e0=ymm2 e1=ymm0 e2=ymm6 e3=ymm3 e4=ymm1 e5=ymm8 e6=ymm4 e7=ymm7 */

/* ---- transpose back + store elements 0..3 ---- */
	vpunpcklqdq	%ymm0, %ymm2, %ymm5
	vpunpckhqdq	%ymm0, %ymm2, %ymm9
	vpunpcklqdq	%ymm3, %ymm6, %ymm10
	vpunpckhqdq	%ymm3, %ymm6, %ymm11
	vperm2i128	$0x20, %ymm10, %ymm5, %ymm12
	vperm2i128	$0x20, %ymm11, %ymm9, %ymm13
	vperm2i128	$0x31, %ymm10, %ymm5, %ymm14
	vperm2i128	$0x31, %ymm11, %ymm9, %ymm15
	vmovdqu		%ymm12,   0(%rsi)
	vmovdqu		%ymm13,  64(%rsi)
	vmovdqu		%ymm14, 128(%rsi)
	vmovdqu		%ymm15, 192(%rsi)
/* ---- transpose back + store elements 4..7 ---- */
	vpunpcklqdq	%ymm8, %ymm1, %ymm5
	vpunpckhqdq	%ymm8, %ymm1, %ymm9
	vpunpcklqdq	%ymm7, %ymm4, %ymm10
	vpunpckhqdq	%ymm7, %ymm4, %ymm11
	vperm2i128	$0x20, %ymm10, %ymm5, %ymm12
	vperm2i128	$0x20, %ymm11, %ymm9, %ymm13
	vperm2i128	$0x31, %ymm10, %ymm5, %ymm14
	vperm2i128	$0x31, %ymm11, %ymm9, %ymm15
	vmovdqu		%ymm12,  32(%rsi)
	vmovdqu		%ymm13,  96(%rsi)
	vmovdqu		%ymm14, 160(%rsi)
	vmovdqu		%ymm15, 224(%rsi)

	addq	$256, %rsi
	decq	%rcx
	jne	.Lblk

/* ---- leftover groups (0..3), scalar ---- */
.Lrem:
	testq	%rdi, %rdi
	je	.Ldone
	.p2align 4
.Lgrp:
	movq	 0(%rsi), %rax
	movq	 8(%rsi), %rcx
	movq	16(%rsi), %rdx
	movq	24(%rsi), %r8
	movq	32(%rsi), %r9
	movq	40(%rsi), %r10
	movq	48(%rsi), %r11
	movq	56(%rsi), %rbx

	SCE	%rax, %rcx		/* 0,1 */
	SCE	%rdx, %r8		/* 2,3 */
	SCE	%r9,  %r10		/* 4,5 */
	SCE	%r11, %rbx		/* 6,7 */
	SCE	%rax, %rdx		/* 0,2 */
	SCE	%rcx, %r8		/* 1,3 */
	SCE	%r9,  %r11		/* 4,6 */
	SCE	%r10, %rbx		/* 5,7 */
	SCE	%rcx, %rdx		/* 1,2 */
	SCE	%r10, %r11		/* 5,6 */
	SCE	%rax, %r9		/* 0,4 */
	SCE	%r8,  %rbx		/* 3,7 */
	SCE	%rcx, %r10		/* 1,5 */
	SCE	%rdx, %r11		/* 2,6 */
	SCE	%rcx, %r9		/* 1,4 */
	SCE	%r8,  %r11		/* 3,6 */
	SCE	%rdx, %r9		/* 2,4 */
	SCE	%r8,  %r10		/* 3,5 */
	SCE	%r8,  %r9		/* 3,4 */

	movq	%rax,  0(%rsi)
	movq	%rcx,  8(%rsi)
	movq	%rdx, 16(%rsi)
	movq	%r8,  24(%rsi)
	movq	%r9,  32(%rsi)
	movq	%r10, 40(%rsi)
	movq	%r11, 48(%rsi)
	movq	%rbx, 56(%rsi)

	addq	$64, %rsi
	decq	%rdi
	jne	.Lgrp

.Ldone:
	vzeroupper
	popq	%rbp
	popq	%rbx
	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
