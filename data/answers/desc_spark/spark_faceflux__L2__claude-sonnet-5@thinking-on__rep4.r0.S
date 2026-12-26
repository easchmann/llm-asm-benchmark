/* call-id: 031909 */
	.section .rodata
	.align 16
ABSMASK:
	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.align 8
C1_3:    .double 0.3333333333333333
C7_6:    .double 1.1666666666666667
C11_6:   .double 1.8333333333333333
C1_6:    .double 0.16666666666666666
C5_6:    .double 0.8333333333333334
C13_12:  .double 1.0833333333333333
C1_4:    .double 0.25
C3:      .double 3.0
C4:      .double 4.0
EPS36:   .double 1e-36
ETA:     .double 1e-99
C0_85:   .double 0.85
C0_1:    .double 0.1
C0_75:   .double 0.75
C0_5:    .double 0.5
ONE:     .double 1.0
HALF:    .double 0.5
GP1:     .double 0.1
GP2:     .double 0.6
GP3:     .double 0.3
GM1:     .double 0.3
GM2:     .double 0.6
GM3:     .double 0.1

	.text
	.globl spark_faceflux
	.type spark_faceflux,@function
spark_faceflux:
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %rbp

	mov %rdi, %r12          /* n */
	mov %rsi, %r13          /* q */
	mov %rdx, %r14          /* shock */
	mov %r8,  %r15          /* flux */
	mov %rcx, %rax          /* hybrid -> tmp */
	movsd %xmm0, %xmm12     /* tiny */
	movsd %xmm1, %xmm13     /* smalldens */
	movsd %xmm2, %xmm14     /* smallpres */
	movsd %xmm3, %xmm15     /* cvisc */

	mov %r12, %rcx
	imul $128, %rcx
	add $784, %rcx
	add $15, %rcx
	and $-16, %rcx
	sub %rcx, %rsp
	mov %rsp, %rbx
	lea (%rbx,%rcx,1), %rdx
	mov %rdx, 464(%rbx)
	mov %rax, 504(%rbx)

	lea 512(%rbx), %r8
	mov %r12, %rax
	add $4, %rax
	lea (%r8,%rax,8), %r10
	mov %r12, %rax
	add $2, %rax
	lea (%r10,%rax,8), %r11
	mov %r12, %rax
	add $2, %rax
	imul $56, %rax
	lea (%r11,%rax,1), %rbp

	/* ---------------- Loop1: flattening f~ ---------------- */
	mov %r13, %rsi
	add $112, %rsi
	mov %r8, %rdi
	mov %r12, %rcx
	add $4, %rcx
.Lloop1:
	movsd -80(%rsi), %xmm0
	movsd -24(%rsi), %xmm1
	movsd 32(%rsi), %xmm2
	movsd 88(%rsi), %xmm3
	movsd 144(%rsi), %xmm4
	movsd 40(%rsi), %xmm5
	movsd -48(%rsi), %xmm6
	movsd 64(%rsi), %xmm7

	movsd %xmm3, %xmm8
	subsd %xmm1, %xmm8
	andpd ABSMASK(%rip), %xmm8

	movsd %xmm4, %xmm9
	subsd %xmm0, %xmm9
	andpd ABSMASK(%rip), %xmm9

	movsd ETA(%rip), %xmm10
	maxsd %xmm9, %xmm10

	movsd %xmm8, %xmm11
	divsd %xmm10, %xmm11

	movsd %xmm5, %xmm9
	mulsd %xmm2, %xmm9
	movsd %xmm8, %xmm10
	divsd %xmm9, %xmm10

	movsd C0_85(%rip), %xmm0
	subsd %xmm11, %xmm0
	divsd C0_1(%rip), %xmm0
	minsd ONE(%rip), %xmm0
	xorpd %xmm9, %xmm9
	maxsd %xmm9, %xmm0

	movsd C0_75(%rip), %xmm1
	subsd %xmm10, %xmm1
	divsd C0_5(%rip), %xmm1
	minsd ONE(%rip), %xmm1

	maxsd %xmm1, %xmm0

	comisd %xmm6, %xmm7
	jb .Lft_cont
	movsd ONE(%rip), %xmm0
.Lft_cont:
	movsd %xmm0, (%rdi)

	add $56, %rsi
	add $8, %rdi
	dec %rcx
	jnz .Lloop1

	/* ---------------- Loop2: fC = min of 3 ---------------- */
	mov %r12, %rcx
	add $2, %rcx
	mov %r10, %rdi
.Lloop2:
	movsd (%r8), %xmm0
	movsd 8(%r8), %xmm1
	minsd %xmm1, %xmm0
	movsd 16(%r8), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, (%rdi)
	add $8, %r8
	add $8, %rdi
	dec %rcx
	jnz .Lloop2

	/* ---------------- Loop3: reconstruction ---------------- */
	mov %r13, %rsi
	add $168, %rsi
	mov %r11, %r8
	mov %rbp, %rdx
	mov %r12, %r9
	add $2, %r9
.Louter3:
	xor %eax, %eax
.Linner3:
	movsd -112(%rsi,%rax,8), %xmm0
	movsd -56(%rsi,%rax,8), %xmm1
	movsd (%rsi,%rax,8), %xmm2
	movsd 56(%rsi,%rax,8), %xmm3
	movsd 112(%rsi,%rax,8), %xmm4

	movsd C1_3(%rip), %xmm5
	mulsd %xmm0, %xmm5
	movsd C7_6(%rip), %xmm6
	mulsd %xmm1, %xmm6
	subsd %xmm6, %xmm5
	movsd C11_6(%rip), %xmm6
	mulsd %xmm2, %xmm6
	addsd %xmm6, %xmm5
	movsd %xmm5, 0(%rbx)

	movsd C5_6(%rip), %xmm5
	mulsd %xmm2, %xmm5
	movsd C1_6(%rip), %xmm6
	mulsd %xmm1, %xmm6
	subsd %xmm6, %xmm5
	movsd C1_3(%rip), %xmm6
	mulsd %xmm3, %xmm6
	addsd %xmm6, %xmm5
	movsd %xmm5, 8(%rbx)

	movsd C1_3(%rip), %xmm5
	mulsd %xmm2, %xmm5
	movsd C5_6(%rip), %xmm6
	mulsd %xmm3, %xmm6
	addsd %xmm6, %xmm5
	movsd C1_6(%rip), %xmm6
	mulsd %xmm4, %xmm6
	subsd %xmm6, %xmm5
	movsd %xmm5, 16(%rbx)

	movsd C5_6(%rip), %xmm5
	mulsd %xmm1, %xmm5
	movsd C1_6(%rip), %xmm6
	mulsd %xmm0, %xmm6
	subsd %xmm6, %xmm5
	movsd C1_3(%rip), %xmm6
	mulsd %xmm2, %xmm6
	addsd %xmm6, %xmm5
	movsd %xmm5, 24(%rbx)

	movsd C1_3(%rip), %xmm5
	mulsd %xmm1, %xmm5
	movsd C5_6(%rip), %xmm6
	mulsd %xmm2, %xmm6
	addsd %xmm6, %xmm5
	movsd C1_6(%rip), %xmm6
	mulsd %xmm3, %xmm6
	subsd %xmm6, %xmm5
	movsd %xmm5, 32(%rbx)

	movsd C11_6(%rip), %xmm5
	mulsd %xmm2, %xmm5
	movsd C7_6(%rip), %xmm6
	mulsd %xmm3, %xmm6
	subsd %xmm6, %xmm5
	movsd C1_3(%rip), %xmm6
	mulsd %xmm4, %xmm6
	addsd %xmm6, %xmm5
	movsd %xmm5, 40(%rbx)

	movsd %xmm0, %xmm5
	subsd %xmm1, %xmm5
	subsd %xmm1, %xmm5
	addsd %xmm2, %xmm5
	mulsd %xmm5, %xmm5
	movsd C13_12(%rip), %xmm6
	mulsd %xmm6, %xmm5
	movsd %xmm0, %xmm7
	movsd C4(%rip), %xmm8
	mulsd %xmm1, %xmm8
	subsd %xmm8, %xmm7
	movsd C3(%rip), %xmm8
	mulsd %xmm2, %xmm8
	addsd %xmm8, %xmm7
	mulsd %xmm7, %xmm7
	movsd C1_4(%rip), %xmm8
	mulsd %xmm8, %xmm7
	addsd %xmm7, %xmm5
	movsd %xmm5, 48(%rbx)

	movsd %xmm1, %xmm5
	subsd %xmm2, %xmm5
	subsd %xmm2, %xmm5
	addsd %xmm3, %xmm5
	mulsd %xmm5, %xmm5
	movsd C13_12(%rip), %xmm6
	mulsd %xmm6, %xmm5
	movsd %xmm1, %xmm7
	subsd %xmm3, %xmm7
	mulsd %xmm7, %xmm7
	movsd C1_4(%rip), %xmm8
	mulsd %xmm8, %xmm7
	addsd %xmm7, %xmm5
	movsd %xmm5, 56(%rbx)

	movsd %xmm2, %xmm5
	subsd %xmm3, %xmm5
	subsd %xmm3, %xmm5
	addsd %xmm4, %xmm5
	mulsd %xmm5, %xmm5
	movsd C13_12(%rip), %xmm6
	mulsd %xmm6, %xmm5
	movsd C3(%rip), %xmm7
	mulsd %xmm2, %xmm7
	movsd C4(%rip), %xmm8
	mulsd %xmm3, %xmm8
	subsd %xmm8, %xmm7
	addsd %xmm4, %xmm7
	mulsd %xmm7, %xmm7
	movsd C1_4(%rip), %xmm8
	mulsd %xmm8, %xmm7
	addsd %xmm7, %xmm5
	movsd %xmm5, 64(%rbx)

	movsd 48(%rbx), %xmm5
	subsd 64(%rbx), %xmm5
	andpd ABSMASK(%rip), %xmm5
	movsd %xmm5, 72(%rbx)

	movsd 48(%rbx), %xmm5
	addsd EPS36(%rip), %xmm5
	movsd 72(%rbx), %xmm6
	divsd %xmm5, %xmm6
	addsd ONE(%rip), %xmm6
	movsd GP1(%rip), %xmm5
	mulsd %xmm6, %xmm5
	movsd %xmm5, 80(%rbx)
	movsd GM1(%rip), %xmm5
	mulsd %xmm6, %xmm5
	movsd %xmm5, 112(%rbx)

	movsd 56(%rbx), %xmm5
	addsd EPS36(%rip), %xmm5
	movsd 72(%rbx), %xmm6
	divsd %xmm5, %xmm6
	addsd ONE(%rip), %xmm6
	movsd GP2(%rip), %xmm5
	mulsd %xmm6, %xmm5
	movsd %xmm5, 88(%rbx)
	movsd GM2(%rip), %xmm5
	mulsd %xmm6, %xmm5
	movsd %xmm5, 120(%rbx)

	movsd 64(%rbx), %xmm5
	addsd EPS36(%rip), %xmm5
	movsd 72(%rbx), %xmm6
	divsd %xmm5, %xmm6
	addsd ONE(%rip), %xmm6
	movsd GP3(%rip), %xmm5
	mulsd %xmm6, %xmm5
	movsd %xmm5, 96(%rbx)
	movsd GM3(%rip), %xmm5
	mulsd %xmm6, %xmm5
	movsd %xmm5, 128(%rbx)

	movsd 80(%rbx), %xmm5
	addsd 88(%rbx), %xmm5
	addsd 96(%rbx), %xmm5
	movsd %xmm5, 104(%rbx)
	movsd 112(%rbx), %xmm5
	addsd 120(%rbx), %xmm5
	addsd 128(%rbx), %xmm5
	movsd %xmm5, 136(%rbx)

	movsd 80(%rbx), %xmm5
	mulsd 0(%rbx), %xmm5
	movsd 88(%rbx), %xmm6
	mulsd 8(%rbx), %xmm6
	addsd %xmm6, %xmm5
	movsd 96(%rbx), %xmm6
	mulsd 16(%rbx), %xmm6
	addsd %xmm6, %xmm5
	divsd 104(%rbx), %xmm5

	movsd 112(%rbx), %xmm6
	mulsd 24(%rbx), %xmm6
	movsd 120(%rbx), %xmm7
	mulsd 32(%rbx), %xmm7
	addsd %xmm7, %xmm6
	movsd 128(%rbx), %xmm7
	mulsd 40(%rbx), %xmm7
	addsd %xmm7, %xmm6
	divsd 136(%rbx), %xmm6

	movsd (%r10), %xmm7
	movsd ONE(%rip), %xmm8
	subsd %xmm7, %xmm8
	mulsd %xmm7, %xmm5
	movsd %xmm2, %xmm10
	mulsd %xmm8, %xmm10
	addsd %xmm10, %xmm5
	mulsd %xmm7, %xmm6
	movsd %xmm2, %xmm9
	mulsd %xmm8, %xmm9
	addsd %xmm9, %xmm6

	movsd %xmm5, %xmm10
	subsd %xmm2, %xmm10
	movsd %xmm2, %xmm11
	subsd %xmm6, %xmm11
	mulsd %xmm11, %xmm10
	xorpd %xmm0, %xmm0
	comisd %xmm0, %xmm10
	jbe .Lmono_clamp3
	jmp .Lmono_done3
.Lmono_clamp3:
	movsd %xmm2, %xmm5
	movsd %xmm2, %xmm6
.Lmono_done3:
	movsd %xmm5, (%r8,%rax,8)
	movsd %xmm6, (%rdx,%rax,8)

	inc %rax
	cmp $7, %rax
	jl .Linner3

	add $56, %rsi
	add $8, %r10
	add $56, %r8
	add $56, %rdx
	dec %r9
	jnz .Louter3

	/* ---------------- Loop4: faces ---------------- */
	xor %r9d, %r9d
	cmp %r12, %r9
	jg .Lloop4_end
.Lloop4:
	mov %r9, %rax
	imul $56, %rax
	lea (%r11,%rax,1), %r8
	lea 56(%rbp,%rax,1), %r10
	lea 168(%r13,%rax,1), %rdx
	lea 56(%rdx), %rsi

	mov (%r14,%r9,8), %rcx
	lea 1(%r9), %rdi
	mov (%r14,%rdi,8), %rdi
	or %rdi, %rcx

	movsd (%r8), %xmm0
	maxsd %xmm13, %xmm0
	movsd %xmm0, (%r8)
	movsd 32(%r8), %xmm0
	maxsd %xmm14, %xmm0
	movsd %xmm0, 32(%r8)
	movsd (%r10), %xmm0
	maxsd %xmm13, %xmm0
	movsd %xmm0, (%r10)
	movsd 32(%r10), %xmm0
	maxsd %xmm14, %xmm0
	movsd %xmm0, 32(%r10)

	movsd (%r8), %xmm0
	comisd %xmm12, %xmm0
	jb .Lface_zero
	movsd (%r10), %xmm0
	comisd %xmm12, %xmm0
	jb .Lface_zero
	movsd 32(%r8), %xmm0
	comisd %xmm12, %xmm0
	jb .Lface_zero
	movsd 32(%r10), %xmm0
	comisd %xmm12, %xmm0
	jb .Lface_zero
	jmp .Lface_compute

.Lface_zero:
	xorpd %xmm0, %xmm0
	movsd %xmm0, 240(%rbx)
	movsd %xmm0, 248(%rbx)
	movsd %xmm0, 256(%rbx)
	movsd %xmm0, 264(%rbx)
	movsd %xmm0, 272(%rbx)
	jmp .Lface_viscosity

.Lface_compute:
	movsd 40(%r8), %xmm0
	mulsd 32(%r8), %xmm0
	divsd (%r8), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, 344(%rbx)

	movsd 40(%r10), %xmm0
	mulsd 32(%r10), %xmm0
	divsd (%r10), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, 352(%rbx)

	movsd 8(%r8), %xmm0
	subsd 344(%rbx), %xmm0
	movsd 8(%r10), %xmm1
	subsd 352(%rbx), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, 280(%rbx)

	movsd 8(%r8), %xmm0
	addsd 344(%rbx), %xmm0
	movsd 8(%r10), %xmm1
	addsd 352(%rbx), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, 288(%rbx)

	movsd 8(%r8), %xmm0
	mulsd %xmm0, %xmm0
	movsd 16(%r8), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%r8), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd (%r8), %xmm0
	mulsd HALF(%rip), %xmm0
	addsd 48(%r8), %xmm0
	movsd %xmm0, 360(%rbx)

	movsd 8(%r10), %xmm0
	mulsd %xmm0, %xmm0
	movsd 16(%r10), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%r10), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd (%r10), %xmm0
	mulsd HALF(%rip), %xmm0
	addsd 48(%r10), %xmm0
	movsd %xmm0, 368(%rbx)

	movsd (%r8), %xmm0
	mulsd 8(%r8), %xmm0
	movsd %xmm0, 0(%rbx)
	movsd %xmm0, %xmm1
	mulsd 8(%r8), %xmm1
	addsd 32(%r8), %xmm1
	movsd %xmm1, 8(%rbx)
	movsd %xmm0, %xmm1
	mulsd 16(%r8), %xmm1
	movsd %xmm1, 16(%rbx)
	movsd %xmm0, %xmm1
	mulsd 24(%r8), %xmm1
	movsd %xmm1, 24(%rbx)
	movsd 360(%rbx), %xmm1
	addsd 32(%r8), %xmm1
	mulsd 8(%r8), %xmm1
	movsd %xmm1, 32(%rbx)

	movsd (%r10), %xmm0
	mulsd 8(%r10), %xmm0
	movsd %xmm0, 40(%rbx)
	movsd %xmm0, %xmm1
	mulsd 8(%r10), %xmm1
	addsd 32(%r10), %xmm1
	movsd %xmm1, 48(%rbx)
	movsd %xmm0, %xmm1
	mulsd 16(%r10), %xmm1
	movsd %xmm1, 56(%rbx)
	movsd %xmm0, %xmm1
	mulsd 24(%r10), %xmm1
	movsd %xmm1, 64(%rbx)
	movsd 368(%rbx), %xmm1
	addsd 32(%r10), %xmm1
	mulsd 8(%r10), %xmm1
	movsd %xmm1, 72(%rbx)

	movsd (%r8), %xmm0
	movsd %xmm0, 80(%rbx)
	movsd (%r8), %xmm0
	mulsd 8(%r8), %xmm0
	movsd %xmm0, 88(%rbx)
	movsd (%r8), %xmm0
	mulsd 16(%r8), %xmm0
	movsd %xmm0, 96(%rbx)
	movsd (%r8), %xmm0
	mulsd 24(%r8), %xmm0
	movsd %xmm0, 104(%rbx)
	movsd 360(%rbx), %xmm0
	movsd %xmm0, 112(%rbx)

	movsd (%r10), %xmm0
	movsd %xmm0, 120(%rbx)
	movsd (%r10), %xmm0
	mulsd 8(%r10), %xmm0
	movsd %xmm0, 128(%rbx)
	movsd (%r10), %xmm0
	mulsd 16(%r10), %xmm0
	movsd %xmm0, 136(%rbx)
	movsd (%r10), %xmm0
	mulsd 24(%r10), %xmm0
	movsd %xmm0, 144(%rbx)
	movsd 368(%rbx), %xmm0
	movsd %xmm0, 152(%rbx)

	movsd 288(%rbx), %xmm0
	subsd 8(%r10), %xmm0
	movsd (%r10), %xmm1
	mulsd 8(%r10), %xmm1
	movsd %xmm1, %xmm2
	mulsd %xmm0, %xmm2
	movsd (%r10), %xmm3
	mulsd %xmm0, %xmm3

	movsd 280(%rbx), %xmm0
	subsd 8(%r8), %xmm0
	movsd (%r8), %xmm1
	mulsd 8(%r8), %xmm1
	movsd %xmm1, %xmm4
	mulsd %xmm0, %xmm4
	movsd (%r8), %xmm5
	mulsd %xmm0, %xmm5

	subsd %xmm4, %xmm2
	addsd 32(%r8), %xmm2
	subsd 32(%r10), %xmm2
	subsd %xmm5, %xmm3
	divsd %xmm3, %xmm2
	movsd %xmm2, 296(%rbx)

	movsd 280(%rbx), %xmm0
	subsd 8(%r8), %xmm0
	movsd %xmm0, 312(%rbx)
	movsd 288(%rbx), %xmm0
	subsd 8(%r10), %xmm0
	movsd %xmm0, 320(%rbx)
	movsd 280(%rbx), %xmm0
	subsd 296(%rbx), %xmm0
	movsd %xmm0, 328(%rbx)
	movsd 288(%rbx), %xmm0
	subsd 296(%rbx), %xmm0
	movsd %xmm0, 336(%rbx)

	movsd (%r8), %xmm0
	mulsd 312(%rbx), %xmm0
	movsd 296(%rbx), %xmm1
	subsd 8(%r8), %xmm1
	mulsd %xmm1, %xmm0
	addsd 32(%r8), %xmm0
	movsd %xmm0, 304(%rbx)

	movsd (%r8), %xmm0
	mulsd 312(%rbx), %xmm0
	divsd 328(%rbx), %xmm0
	movsd %xmm0, 160(%rbx)
	movsd %xmm0, %xmm1
	mulsd 296(%rbx), %xmm1
	movsd %xmm1, 168(%rbx)
	movsd (%r8), %xmm1
	mulsd 16(%r8), %xmm1
	mulsd 312(%rbx), %xmm1
	divsd 328(%rbx), %xmm1
	movsd %xmm1, 176(%rbx)
	movsd (%r8), %xmm1
	mulsd 24(%r8), %xmm1
	mulsd 312(%rbx), %xmm1
	divsd 328(%rbx), %xmm1
	movsd %xmm1, 184(%rbx)
	movsd 360(%rbx), %xmm1
	mulsd 312(%rbx), %xmm1
	movsd 304(%rbx), %xmm2
	mulsd 296(%rbx), %xmm2
	addsd %xmm2, %xmm1
	movsd 32(%r8), %xmm2
	mulsd 8(%r8), %xmm2
	subsd %xmm2, %xmm1
	divsd 328(%rbx), %xmm1
	movsd %xmm1, 192(%rbx)

	movsd (%r10), %xmm0
	mulsd 320(%rbx), %xmm0
	divsd 336(%rbx), %xmm0
	movsd %xmm0, 200(%rbx)
	movsd %xmm0, %xmm1
	mulsd 296(%rbx), %xmm1
	movsd %xmm1, 208(%rbx)
	movsd (%r10), %xmm1
	mulsd 16(%r10), %xmm1
	mulsd 320(%rbx), %xmm1
	divsd 336(%rbx), %xmm1
	movsd %xmm1, 216(%rbx)
	movsd (%r10), %xmm1
	mulsd 24(%r10), %xmm1
	mulsd 320(%rbx), %xmm1
	divsd 336(%rbx), %xmm1
	movsd %xmm1, 224(%rbx)
	movsd 368(%rbx), %xmm1
	mulsd 320(%rbx), %xmm1
	movsd 304(%rbx), %xmm2
	mulsd 296(%rbx), %xmm2
	addsd %xmm2, %xmm1
	movsd 32(%r10), %xmm2
	mulsd 8(%r10), %xmm2
	subsd %xmm2, %xmm1
	divsd 336(%rbx), %xmm1
	movsd %xmm1, 232(%rbx)

	mov 504(%rbx), %rax
	test %rax, %rax
	jz .Luse_hllc
	test %rcx, %rcx
	jz .Luse_hllc
	jmp .Luse_hybrid

.Luse_hllc:
	movsd 280(%rbx), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jae .Lhllc_SLge0
	movsd 296(%rbx), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jae .Lhllc_ustarge0
	movsd 288(%rbx), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jae .Lhllc_SRge0

	movsd 40(%rbx), %xmm0
	movsd %xmm0, 240(%rbx)
	movsd 48(%rbx), %xmm0
	movsd %xmm0, 248(%rbx)
	movsd 56(%rbx), %xmm0
	movsd %xmm0, 256(%rbx)
	movsd 64(%rbx), %xmm0
	movsd %xmm0, 264(%rbx)
	movsd 72(%rbx), %xmm0
	movsd %xmm0, 272(%rbx)
	jmp .Lface_viscosity

.Lhllc_SRge0:
	movsd 200(%rbx), %xmm0
	subsd 120(%rbx), %xmm0
	mulsd 288(%rbx), %xmm0
	addsd 40(%rbx), %xmm0
	movsd %xmm0, 240(%rbx)
	movsd 208(%rbx), %xmm0
	subsd 128(%rbx), %xmm0
	mulsd 288(%rbx), %xmm0
	addsd 48(%rbx), %xmm0
	movsd %xmm0, 248(%rbx)
	movsd 216(%rbx), %xmm0
	subsd 136(%rbx), %xmm0
	mulsd 288(%rbx), %xmm0
	addsd 56(%rbx), %xmm0
	movsd %xmm0, 256(%rbx)
	movsd 224(%rbx), %xmm0
	subsd 144(%rbx), %xmm0
	mulsd 288(%rbx), %xmm0
	addsd 64(%rbx), %xmm0
	movsd %xmm0, 264(%rbx)
	movsd 232(%rbx), %xmm0
	subsd 152(%rbx), %xmm0
	mulsd 288(%rbx), %xmm0
	addsd 72(%rbx), %xmm0
	movsd %xmm0, 272(%rbx)
	jmp .Lface_viscosity

.Lhllc_ustarge0:
	movsd 160(%rbx), %xmm0
	subsd 80(%rbx), %xmm0
	mulsd 280(%rbx), %xmm0
	addsd 0(%rbx), %xmm0
	movsd %xmm0, 240(%rbx)
	movsd 168(%rbx), %xmm0
	subsd 88(%rbx), %xmm0
	mulsd 280(%rbx), %xmm0
	addsd 8(%rbx), %xmm0
	movsd %xmm0, 248(%rbx)
	movsd 176(%rbx), %xmm0
	subsd 96(%rbx), %xmm0
	mulsd 280(%rbx), %xmm0
	addsd 16(%rbx), %xmm0
	movsd %xmm0, 256(%rbx)
	movsd 184(%rbx), %xmm0
	subsd 104(%rbx), %xmm0
	mulsd 280(%rbx), %xmm0
	addsd 24(%rbx), %xmm0
	movsd %xmm0, 264(%rbx)
	movsd 192(%rbx), %xmm0
	subsd 112(%rbx), %xmm0
	mulsd 280(%rbx), %xmm0
	addsd 32(%rbx), %xmm0
	movsd %xmm0, 272(%rbx)
	jmp .Lface_viscosity

.Lhllc_SLge0:
	movsd 0(%rbx), %xmm0
	movsd %xmm0, 240(%rbx)
	movsd 8(%rbx), %xmm0
	movsd %xmm0, 248(%rbx)
	movsd 16(%rbx), %xmm0
	movsd %xmm0, 256(%rbx)
	movsd 24(%rbx), %xmm0
	movsd %xmm0, 264(%rbx)
	movsd 32(%rbx), %xmm0
	movsd %xmm0, 272(%rbx)
	jmp .Lface_viscosity

.Luse_hybrid:
	movsd 280(%rbx), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	ja .Lhyb_SLpos
	movsd 288(%rbx), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jb .Lhyb_SRneg

	movsd 288(%rbx), %xmm2
	movsd 280(%rbx), %xmm3
	movsd %xmm2, %xmm4
	subsd %xmm3, %xmm4
	movsd %xmm4, 488(%rbx)
	movsd %xmm2, %xmm5
	mulsd %xmm3, %xmm5
	movsd %xmm5, 496(%rbx)

	movsd 288(%rbx), %xmm0
	mulsd 0(%rbx), %xmm0
	movsd 280(%rbx), %xmm1
	mulsd 40(%rbx), %xmm1
	subsd %xmm1, %xmm0
	movsd 120(%rbx), %xmm1
	subsd 80(%rbx), %xmm1
	mulsd 496(%rbx), %xmm1
	addsd %xmm1, %xmm0
	divsd 488(%rbx), %xmm0
	movsd %xmm0, 240(%rbx)

	movsd 288(%rbx), %xmm0
	mulsd 8(%rbx), %xmm0
	movsd 280(%rbx), %xmm1
	mulsd 48(%rbx), %xmm1
	subsd %xmm1, %xmm0
	movsd 128(%rbx), %xmm1
	subsd 88(%rbx), %xmm1
	mulsd 496(%rbx), %xmm1
	addsd %xmm1, %xmm0
	divsd 488(%rbx), %xmm0
	movsd %xmm0, 248(%rbx)

	movsd 288(%rbx), %xmm0
	mulsd 16(%rbx), %xmm0
	movsd 280(%rbx), %xmm1
	mulsd 56(%rbx), %xmm1
	subsd %xmm1, %xmm0
	movsd 136(%rbx), %xmm1
	subsd 96(%rbx), %xmm1
	mulsd 496(%rbx), %xmm1
	addsd %xmm1, %xmm0
	divsd 488(%rbx), %xmm0
	movsd %xmm0, 256(%rbx)

	movsd 288(%rbx), %xmm0
	mulsd 24(%rbx), %xmm0
	movsd 280(%rbx), %xmm1
	mulsd 64(%rbx), %xmm1
	subsd %xmm1, %xmm0
	movsd 144(%rbx), %xmm1
	subsd 104(%rbx), %xmm1
	mulsd 496(%rbx), %xmm1
	addsd %xmm1, %xmm0
	divsd 488(%rbx), %xmm0
	movsd %xmm0, 264(%rbx)

	movsd 288(%rbx), %xmm0
	mulsd 32(%rbx), %xmm0
	movsd 280(%rbx), %xmm1
	mulsd 72(%rbx), %xmm1
	subsd %xmm1, %xmm0
	movsd 152(%rbx), %xmm1
	subsd 112(%rbx), %xmm1
	mulsd 496(%rbx), %xmm1
	addsd %xmm1, %xmm0
	divsd 488(%rbx), %xmm0
	movsd %xmm0, 272(%rbx)
	jmp .Lface_viscosity

.Lhyb_SLpos:
	movsd 0(%rbx), %xmm0
	movsd %xmm0, 240(%rbx)
	movsd 8(%rbx), %xmm0
	movsd %xmm0, 248(%rbx)
	movsd 16(%rbx), %xmm0
	movsd %xmm0, 256(%rbx)
	movsd 24(%rbx), %xmm0
	movsd %xmm0, 264(%rbx)
	movsd 32(%rbx), %xmm0
	movsd %xmm0, 272(%rbx)
	jmp .Lface_viscosity

.Lhyb_SRneg:
	movsd 40(%rbx), %xmm0
	movsd %xmm0, 240(%rbx)
	movsd 48(%rbx), %xmm0
	movsd %xmm0, 248(%rbx)
	movsd 56(%rbx), %xmm0
	movsd %xmm0, 256(%rbx)
	movsd 64(%rbx), %xmm0
	movsd %xmm0, 264(%rbx)
	movsd 72(%rbx), %xmm0
	movsd %xmm0, 272(%rbx)

.Lface_viscosity:
	movsd 8(%rdx), %xmm0
	subsd 8(%rsi), %xmm0
	xorpd %xmm1, %xmm1
	maxsd %xmm1, %xmm0
	mulsd %xmm15, %xmm0
	movsd %xmm0, 384(%rbx)

	movsd 8(%rdx), %xmm0
	mulsd %xmm0, %xmm0
	movsd 16(%rdx), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%rdx), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd (%rdx), %xmm0
	mulsd HALF(%rip), %xmm0
	addsd 48(%rdx), %xmm0
	movsd %xmm0, 392(%rbx)

	movsd 8(%rsi), %xmm0
	mulsd %xmm0, %xmm0
	movsd 16(%rsi), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%rsi), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd (%rsi), %xmm0
	mulsd HALF(%rip), %xmm0
	addsd 48(%rsi), %xmm0
	movsd %xmm0, 400(%rbx)

	mov %r9, %rax
	imul $40, %rax
	lea (%r15,%rax,1), %r8

	movsd (%rdx), %xmm0
	subsd (%rsi), %xmm0
	mulsd 384(%rbx), %xmm0
	addsd 240(%rbx), %xmm0
	movsd %xmm0, 0(%r8)

	movsd (%rdx), %xmm0
	mulsd 8(%rdx), %xmm0
	movsd (%rsi), %xmm1
	mulsd 8(%rsi), %xmm1
	subsd %xmm1, %xmm0
	mulsd 384(%rbx), %xmm0
	addsd 248(%rbx), %xmm0
	movsd %xmm0, 8(%r8)

	movsd (%rdx), %xmm0
	mulsd 16(%rdx), %xmm0
	movsd (%rsi), %xmm1
	mulsd 16(%rsi), %xmm1
	subsd %xmm1, %xmm0
	mulsd 384(%rbx), %xmm0
	addsd 256(%rbx), %xmm0
	movsd %xmm0, 16(%r8)

	movsd (%rdx), %xmm0
	mulsd 24(%rdx), %xmm0
	movsd (%rsi), %xmm1
	mulsd 24(%rsi), %xmm1
	subsd %xmm1, %xmm0
	mulsd 384(%rbx), %xmm0
	addsd 264(%rbx), %xmm0
	movsd %xmm0, 24(%r8)

	movsd 392(%rbx), %xmm0
	subsd 400(%rbx), %xmm0
	mulsd 384(%rbx), %xmm0
	addsd 272(%rbx), %xmm0
	movsd %xmm0, 32(%r8)

	inc %r9
	cmp %r12, %r9
	jle .Lloop4
.Lloop4_end:

	mov 464(%rbx), %rsp
	pop %rbp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret
	.size spark_faceflux, .-spark_faceflux
