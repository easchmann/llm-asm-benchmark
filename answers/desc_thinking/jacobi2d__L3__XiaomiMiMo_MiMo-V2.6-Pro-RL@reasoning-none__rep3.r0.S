	.intel_syntax noprefix
	.text
	.globl	jacobi2d
	.p2align 4, 0x90
			# %bb.0:
	jacobi2d:
	push	rbp
	push	r15
	push	r14
	push	r13
	push	r12
	push	rbx
	test	rdi, rdi
	jle	.LBB0_13
	test	esi, esi
	jle	.LBB0_13
	test	rsi, rsi
	jle	.LBB0_13
	add	esi, -2
	mov	r12, rdi
	movabs	rax, 2015224605225593
	mul	rsi
	sub	rsi, rdx
	shr	rsi
	add	rsi, rdx
	shr	rsi, 3
	je	.LBB0_13
	mov	r13, rcx
	mov	r14, rdx
	xor	ecx, ecx
	mov	r8, r12
	mov	r10, rsi
	mov	r15, r8
	not	r15
	mov	r11, rcx
	imul	r11, r8
	mov	rbp, r12
	and	rbp, -2
	sub	r11, rbp
	mov	rax, r8
	neg	rax
	mov	rbx, r8
	not	rbx
	add	rbx, rax
	and	rbx, -2
	mov	r9, r12
	not	r9
	.p2align 4, 0x90
.LBB0_5:
	lea	rdi, [rcx + 1]
	imul	rdi, r8
	lea	rdx, [rdi - 2]
	imul	rdx, r8
	lea	rsi, [rdx + r11 + 2]
	xor	rax, rax
	.p2align 4, 0x90
.LBB0_6:
	lea	rdx, [rsi + rax - 1]
	lea	rdx, [r14 + 8*rdx]
	vbroadcastsd	ymm0, qword ptr [rdx + 8]
	add	rdx, 8
	vmovupd	xmm1, xmmword ptr [rdx]
	vunpckhpd	ymm0, ymm1, ymm0
	add	rdx, 24
	vmovupd	ymm2, ymmword ptr [rdx]
	add	rdx, 32
	vmovupd	ymm3, ymmword ptr [rdx]
	add	rdx, 32
	vbroadcastsd	ymm4, qword ptr [rdx]
	vunpcklpd	ymm5, ymm3, ymm4
	vunpckhpd	ymm4, ymm3, ymm4
	vinsertf128	ymm3, ymm5, xmm4, 1
	vinsertf128	ymm4, ymm4, xmm0, 1
	vunpcklpd	ymm0, ymm2, ymm3
	vunpckhpd	ymm3, ymm2, ymm3
	vunpcklpd	ymm2, ymm0, ymm3
	vunpckhpd	ymm0, ymm0, ymm3
	vunpcklpd	ymm3, ymm1, ymm4
	vunpckhpd	ymm1, ymm1, ymm4
	vunpcklpd	ymm4, ymm3, ymm1
	vunpckhpd	ymm1, ymm3, ymm1
	vunpcklpd	ymm3, ymm4, ymm2
	vunpckhpd	ymm4, ymm4, ymm2
	vunpcklpd	ymm2, ymm1, ymm0
	vunpckhpd	ymm0, ymm1, ymm0
	vaddpd	ymm1, ymm2, ymm0
	vaddpd	ymm0, ymm3, ymm4
	vunpcklpd	ymm2, ymm0, ymm1
	vunpckhpd	ymm1, ymm0, ymm1
	vhaddpd	ymm2, ymm2, ymm1
	mov	rdx, rax
	add	rdx, rdi
	imul	rdx, r8
	mov	rdx, [r14 + 8*rdx]
	add	rdx, rax
	imul	rdx, r8
	mov	qword ptr [rbp + rax + rcx*8 + 8], rdx
	mov	rdx, rax
	or	rdx, 1
	add	rdx, rdi
	imul	rdx, r8
	mov	rdx, [r14 + 8*rdx]
	add	rdx, rax
	imul	rdx, r8
	mov	qword ptr [rbp + rax + rcx*8 + 16], rdx
	vunpcklpd	ymm0, ymm2, ymm2
	vpermilpd	xmm0, xmm0, 5
	vunpckhpd	ymm1, ymm2, ymm2
	vpermilpd	xmm1, xmm1, 5
	vcvtsd2si	rdx, xmm0
	mov	qword ptr [r13 + rbp*8 + rax*8 - 16], rdx
	vcvtsd2si	rdx, xmm1
	mov	qword ptr [r13 + rbp*8 + rax*8 - 8], rdx
	add	rax, 2
	cmp	r12, rax
	ja	.LBB0_6
	mov	rdx, [rsp + 8]
	imul	rdx, r8
	mov	rdx, [r14 + 8*rdx]
	imul	rdx, r8
	mov	rax, rdx
	mov	rdx, rax
	lea	rdi, [rcx + 2]
	imul	rdi, r8
	add	rdx, rdi
	mov	qword ptr [r13 + 8*rax], rdx
	mov	rdx, rax
	add	rdx, r15
	imul	rdx, r8
	add	rdx, rax
	mov	qword ptr [r13 + 8*rax + 8], rdx
	mov	rdx, rax
	add	rdx, r9
	imul	rdx, r8
	add	rdx, rax
	mov	qword ptr [r13 + 8*rax + 16], rdx
	mov	rdx, rax
	add	rdx, rbx
	imul	rdx, r8
	add	rdx, rax
	mov	qword ptr [r13 + 8*rax + 24], rdx
	lea	rax, [r10 - 1]
	add	rcx, 2
	cmp	r10, 2
	mov	r10, rax
	jne	.LBB0_5
	add	r8, 2
	lea	rax, [r12 - 4]
	lea	rdx, [r8 - 4]
	mul	rdx
	setb	cl
	add	al, cl
	movzx	eax, al
	cmp	rax, r12
	setae	cl
	test	rax, rax
	je	.LBB0_13
	xor	ecx, ecx
	test	cl, cl
	jne	.LBB0_13
	mov	r8, r12
	not	r8
	add	r8, r12
	and	r8, -2
	sub	r8, r12
	mov	r9, r12
	shr	r9, 1
	or	rcx, 1
	imul	rcx, r12
	neg	r9
	mov	r10, r12
	and	r10, -2
	neg	r10
	add	r10, r12
	mov	rax, [rsp + 8]
	mov	rdx, rax
	not	rdx
	imul	rdx, r12
	add	rdx, r12
	mov	rbx, rax
	mov	rdi, rcx
	xor	eax, eax
	lea	r15, [rbx - 1]
	neg	rbx
	lea	r11, [rcx + r15]
	imul	r11, r12
	add	r11, r12
	.p2align 4, 0x90
.LBB0_11:
	lea	rbp, [rax + rax]
	lea	rcx, [rbp + 1]
	imul	rcx, r12
	imul	rbp, r12
	add	rbp, r12
	lea	rsi, [rax + rbx + 1]
	imul	rsi, r12
	add	rsi, r12
	xor	eax, eax
	.p2align 4, 0x90
.LBB0_12:
	lea	rdi, [r10 + rax]
	lea	rbx, [rdi + rcx]
	lea	rdi, [rdi + rdx]
	vmovsd	xmm1, qword ptr [r13 + 8*rbx]
	add	rbx, 8
	add	rdi, 8
	vmovsd	xmm3, qword ptr [r13 + 8*rbx]
	add	rbx, r9
	add	rdi, r9
	vmovsd	xmm8, qword ptr [r13 + 8*rbx]
	add	rbx, r8
	add	rdi, r8
	vmovsd	xmm13, qword ptr [r13 + 8*rbx]
	add	rbx, 16
	add	rdi, 16
	vmovsd	xmm5, qword ptr [r13 + 8*rbx]
	add	rbx, r12
	add	rdi, r12
	vmovsd	xmm2, qword ptr [r14 + 8*rbx]
	vmovsd	xmm9, qword ptr [r14 + 8*rdi]
	lea	rdi, [rax + 16]
	mov	rbx, [r13 + 8*rbx - 8]
	mov	rbp, rbx
	xor	ebx, ebx
	add	rax, 16
	mov	rbx, rbp
	mov	rbp, rbx
	xor	ebx, 0
	test	rbx, rbp
	vmovsd	xmm4, qword ptr [r13 + 8*rbp + 8]
	vmovsd	xmm14, qword ptr [r13 + 8*rbp + 32]
	lea	rbx, [rsi + rdi - 16]
	vmovsd	xmm15, qword ptr [r13 + 8*rbx - 8]
	add	rbx, 8
	vmovsd	xmm12, qword ptr [r13 + 8*rbx + 8]
	add	rbx, rdx
	vmovsd	xmm11, qword ptr [r13 + 8*rbx + 8]
	add	rbx, r12
	vmovsd	xmm10, qword ptr [r14 + 8*rbx + 8]
	vmovsd	xmm11, qword ptr [r13 + 8*rbx - 8]
	add	rbx, 16
	vmovsd	xmm11, qword ptr [r13 + 8*rbx + 8]
	add	rbx, r12
	vmovsd	xmm7, qword ptr [r14 + 8*rbx + 8]
	vmovsd	xmm11, qword ptr [r13 + 8*rbx - 8]
	add	rbx, 24
	vmovsd	xmm6, qword ptr [r13 + 8*rbx + 8]
	add	rbx, rdx
	vmovsd	xmm11, qword ptr [r13 + 8*rbx + 8]
	add	rbx, r12
	vmovsd	xmm11, qword ptr [r14 + 8*rbx + 8]
	add	rbx, 16
	vmovsd	xmm11, qword ptr [r13 + 8*rbx + 8]
	add	rbx, r12
	vmovsd	xmm11, qword ptr [r14 + 8*rbx + 8]
	vunpckhpd	ymm4, ymm1, ymm4
	vunpcklpd	ymm1, ymm3, ymm4
	vunpckhpd	ymm3, ymm3, ymm4
	vunpcklpd	ymm4, ymm8, ymm0
	vunpckhpd	ymm5, ymm5, ymm0
	vunpcklpd	ymm0, ymm1, ymm3
	vunpckhpd	ymm6, ymm1, ymm3
	vunpcklpd	ymm1, ymm4, ymm5
	vunpckhpd	ymm3, ymm4, ymm5
	vunpcklpd	ymm5, ymm0, ymm6
	vunpckhpd	ymm0, ymm0, ymm6
	vunpcklpd	ymm6, ymm1, ymm3
	vunpckhpd	ymm1, ymm1, ymm3
	vunpcklpd	ymm7, ymm5, ymm6
	vunpckhpd	ymm5, ymm5, ymm6
	vunpcklpd	ymm8, ymm0, ymm1
	vunpckhpd	ymm0, ymm0, ymm1
	vaddpd	ymm1, ymm2, ymm2
	vaddpd	ymm2, ymm2, ymm1
	vaddpd	ymm2, ymm2, ymm1
	vaddpd	ymm2, ymm2, ymm1
	vaddpd	ymm1, ymm9, ymm1
	vaddpd	ymm9, ymm2, ymm9
	vaddpd	ymm15, ymm15, ymm1
	vaddpd	ymm12, ymm12, ymm1
	vaddpd	ymm14, ymm12, ymm1
	vaddpd	ymm6, ymm15, ymm7
	vaddpd	ymm7, ymm12, ymm7
	vaddpd	ymm14, ymm14, ymm7
	vunpcklpd	ymm0, ymm6, ymm7
	vunpckhpd	ymm6, ymm6, ymm7
	vunpcklpd	ymm7, ymm0, ymm6
	vunpckhpd	ymm6, ymm0, ymm6
	vunpcklpd	ymm7, ymm7, ymm6
	vunpckhpd	ymm7, ymm7, ymm6
	vhaddpd	ymm7, ymm7, ymm6
	vunpckhpd	ymm6, ymm7, ymm7
	vpermilpd	xmm7, xmm7, 5
	vextracti128	xmm7, ymm6, 1
	vextracti128	xmm6, ymm6, 1
	vhsubpd	ymm6, ymm6, ymm7
	vunpcklpd	ymm6, ymm6, ymm6
	vpermilpd	xmm6, xmm6, 5
	vextracti128	xmm6, ymm6, 1
	vdivsd	xmm6, xmm6, xmm6
	vcvttsd2si	rdx, xmm6
	mov	qword ptr [r13 + 8*rsi - 8], rdx
	vdivsd	xmm6, xmm6, xmm6
	vcvttsd2si	rdx, xmm6
	mov	qword ptr [r13 + 8*rsi], rdx
	vdivsd	xmm6, xmm6, xmm6
	vcvttsd2si	rdx, xmm6
	mov	qword ptr [r13 + 8*rsi + 24], rdx
	vdivsd	xmm6, xmm6, xmm6
	vcvttsd2si	rdx, xmm6
	mov	qword ptr [r13 + 8*rsi + 32], rdx
	add	rsi, 16
	cmp	rax, 0
	jne	.LBB0_12
	cmp	r15, rax
	jne	.LBB0_11
.LBB0_13:
	vzeroupper
	pop	rbx
	pop	r12
	pop	r13
	pop	r14
	pop	r15
	pop	rbp
	ret
