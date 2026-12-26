	.text
	.globl	fft
	.type	fft, @function
fft:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r11
	shlq	$4, %r11		# nb = 16*n  (total bytes per array)
	movq	%rdi, %rax
	shlq	$3, %rax		# 8*n : top mask for reversed counter / initial tw stride

/* ---------------- bit-reversal permutation copy ---------------- */
	xorq	%r8, %r8		# byte offset into x (16*i)
	xorq	%r9, %r9		# byte offset into y (16*rev(i))
.Lbr_loop:
	vmovupd	(%rdx,%r8), %xmm0
	vmovupd	%xmm0, (%rcx,%r9)
	addq	$16, %r8
	cmpq	%r11, %r8
	jae	.Lbr_done
	movq	%rax, %r10		# mask = 16*(n/2)
.Lbr_inc:
	testq	%r10, %r9
	jz	.Lbr_set
	xorq	%r10, %r9
	shrq	$1, %r10
	jmp	.Lbr_inc
.Lbr_set:
	orq	%r10, %r9
	jmp	.Lbr_loop
.Lbr_done:

/* ---------------- butterfly stages ---------------- */
	movq	$32, %r8		# lenb = 16*len, len = 2
	movq	%rax, %r10		# stride = 16*step = 8*n
.Lstage_loop:
	cmpq	%r11, %r8
	ja	.Ldone
	movq	%r8, %r9
	shrq	$1, %r9			# halfb = 16*half
	cmpq	$16, %r9
	je	.Lstage2

/* ---- general stage: half >= 2 (halfb is a multiple of 32) ---- */
	movq	%rcx, %rbx		# a = y
	leaq	(%rcx,%r11), %r15	# end of y
.Ls_loop:
	leaq	(%rbx,%r9), %r12	# b = a + halfb
	movq	%r12, %r14		# a-limit for this block
	movq	%rsi, %r13		# tw pointer
.Lj_loop:
	vmovupd	(%r13), %xmm0
	vinsertf128 $1, (%r13,%r10), %ymm0, %ymm0	# wr0,wi0,wr1,wi1
	vmovddup %ymm0, %ymm1				# wr0,wr0,wr1,wr1
	vpermilpd $0x0f, %ymm0, %ymm2			# wi0,wi0,wi1,wi1
	vmovupd	(%r12), %ymm3				# br0,bi0,br1,bi1
	vpermilpd $0x05, %ymm3, %ymm4			# bi0,br0,bi1,br1
	vmulpd	%ymm1, %ymm3, %ymm3
	vmulpd	%ymm2, %ymm4, %ymm4
	vaddsubpd %ymm4, %ymm3, %ymm3			# tr0,ti0,tr1,ti1
	vmovupd	(%rbx), %ymm5
	vaddpd	%ymm3, %ymm5, %ymm6
	vsubpd	%ymm3, %ymm5, %ymm7
	vmovupd	%ymm6, (%rbx)
	vmovupd	%ymm7, (%r12)
	addq	$32, %rbx
	addq	$32, %r12
	leaq	(%r13,%r10,2), %r13
	cmpq	%r14, %rbx
	jb	.Lj_loop
	addq	%r9, %rbx		# next block
	cmpq	%r15, %rbx
	jb	.Ls_loop
	jmp	.Lstage_next

/* ---- len == 2 stage: only j = 0, twiddle = tw[0], tw[1] ---- */
.Lstage2:
	movq	%rcx, %rbx
	leaq	(%rcx,%r11), %r15
	cmpq	$64, %r11
	jb	.Lstage2_one
	vmovupd	(%rsi), %xmm0
	vinsertf128 $1, %xmm0, %ymm0, %ymm0	# wr,wi,wr,wi
	vmovddup %ymm0, %ymm1			# wr x4
	vpermilpd $0x0f, %ymm0, %ymm2		# wi x4
.Lstage2_loop:
	vmovupd	(%rbx), %ymm3			# a0r,a0i,b0r,b0i
	vmovupd	32(%rbx), %ymm4			# a1r,a1i,b1r,b1i
	vperm2f128 $0x20, %ymm4, %ymm3, %ymm5	# A : a0, a1
	vperm2f128 $0x31, %ymm4, %ymm3, %ymm6	# B : b0, b1
	vpermilpd $0x05, %ymm6, %ymm7
	vmulpd	%ymm1, %ymm6, %ymm6
	vmulpd	%ymm2, %ymm7, %ymm7
	vaddsubpd %ymm7, %ymm6, %ymm6		# T
	vaddpd	%ymm6, %ymm5, %ymm8
	vsubpd	%ymm6, %ymm5, %ymm9
	vperm2f128 $0x20, %ymm9, %ymm8, %ymm10
	vperm2f128 $0x31, %ymm9, %ymm8, %ymm11
	vmovupd	%ymm10, (%rbx)
	vmovupd	%ymm11, 32(%rbx)
	addq	$64, %rbx
	cmpq	%r15, %rbx
	jb	.Lstage2_loop
	jmp	.Lstage_next
.Lstage2_one:
	vmovupd	(%rsi), %xmm0
	vmovddup %xmm0, %xmm1
	vpermilpd $0x03, %xmm0, %xmm2
	vmovupd	16(%rcx), %xmm3
	vpermilpd $0x01, %xmm3, %xmm4
	vmulpd	%xmm1, %xmm3, %xmm3
	vmulpd	%xmm2, %xmm4, %xmm4
	vaddsubpd %xmm4, %xmm3, %xmm3
	vmovupd	(%rcx), %xmm5
	vaddpd	%xmm3, %xmm5, %xmm6
	vsubpd	%xmm3, %xmm5, %xmm7
	vmovupd	%xmm6, (%rcx)
	vmovupd	%xmm7, 16(%rcx)

.Lstage_next:
	shlq	$1, %r8
	shrq	$1, %r10
	jmp	.Lstage_loop

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	fft, .-fft
	.section	.note.GNU-stack,"",@progbits
