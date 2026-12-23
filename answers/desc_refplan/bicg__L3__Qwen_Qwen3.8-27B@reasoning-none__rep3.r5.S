	.text
	.globl bicg
	.type bicg, @function
bicg:
	movq    8(%rsp), %r10       # r10 = r

	# Clear s[0..m-1]
	vxorpd  %ymm0, %ymm0, %ymm0
	movq    %rdi, %r11
	andq    $-4, %r11
	movq    %rcx, %r12
	jmp     .Lchk_clear_vec
.Lloop_clear_vec:
	vmovupd %ymm0, (%r12)
	addq    $32, %r12
	subq    $4, %r11
.Lchk_clear_vec:
	testq   %r11, %r11
	jg      .Lloop_clear_vec

	movq    %rdi, %r13
	subq    %r11, %r13
.Lchk_clear_scalar:
	testq   %r13, %r13
	jle     .Ldone_clear
	vmovupd %xmm0, (%r12)
	addq    $8, %r12
	decq    %r13
	jmp     .Lchk_clear_scalar
.Ldone_clear:

	# Row loop
	movq    %rsi, %r14
	movq    %rdi, %r15
	movq    %r15, %r16
	andq    $-4, %r16
.Lchk_row:
	testq   %r14, %r14
	jle     .Lend

	vxorpd  %ymm2, %ymm2, %ymm2
	vbroadcastsd (%r10), %ymm3

	movq    %rdx, %rax
	movq    %r9, %rbx
	movq    %rcx, %r12
	movq    %r16, %r17

.Lchk_vec:
	testq   %r17, %r17
	jle     .Ldone_vec
	vmovupd (%rax), %ymm4
	vmovupd (%rbx), %ymm5
	vmulpd  %ymm5, %ymm4, %ymm4
	vaddpd  %ymm4, %ymm2, %ymm2

	vmovupd (%rax), %ymm5
	vmulpd  %ymm3, %ymm5, %ymm5
	vaddpd  %ymm5, (%r12), %ymm5
	vmovupd %ymm5, (%r12)

	addq    $32, %rax
	addq    $32, %rbx
	addq    $32, %r12
	subq    $4, %r17
	jmp     .Lchk_vec
.Ldone_vec:

	# Reduce
	vextractf128 $1, %ymm2, %xmm1
	vaddpd  %xmm1, %xmm2, %xmm2
	vshufpd $1, %xmm2, %xmm2, %xmm1
	vaddpd  %xmm1, %xmm2, %xmm2

	# Scalar tail
	movq    %r15, %r18
	subq    %r16, %r18
.Lchk_scalar:
	testq   %r18, %r18
	jle     .Ldone_scalar
	vmovupd (%rax), %xmm4
	vmovupd (%rbx), %xmm5
	vmulsd  %xmm5, %xmm4, %xmm4
	vaddsd  %xmm4, %xmm2, %xmm2

	vmovupd (%rax), %xmm5
	vmulsd  %xmm3, %xmm5, %xmm5
	vmovupd (%r12), %xmm6
	vaddsd  %xmm5, %xmm6, %xmm6
	vmovupd %xmm6, (%r12)

	addq    $8, %rax
	addq    $8, %rbx
	addq    $8, %r12
	decq    %r18
	jmp     .Lchk_scalar
.Ldone_scalar:

	vmovupd %xmm2, (%r8)

	addq    $8, %r10
	addq    $8, %r8
	movq    %r15, %rax
	leaq    (%rdx,%rax,8), %rdx
	decq    %r14
	jmp     .Lchk_row
.Lend:
	vzeroupper
	ret
	.size bicg, .-bicg
