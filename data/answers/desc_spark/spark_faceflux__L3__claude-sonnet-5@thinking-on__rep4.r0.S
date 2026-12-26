# spark_faceflux.S
# x86-64 AT&T syntax, GNU assembler, System V calling convention.

	.section .rodata
	.align 16
abs_mask:
	.quad 0x7fffffffffffffff
	.quad 0x7fffffffffffffff

	.align 8
c_zero:    .double 0.0
c_one:     .double 1.0
c_two:     .double 2.0
c_three:   .double 3.0
c_four:    .double 4.0
c_five:    .double 5.0
c_six:     .double 6.0
c_seven:   .double 7.0
c_eleven:  .double 11.0
c_quarter: .double 0.25
c_half:    .double 0.5
c_13_12:   .double 1.0833333333333333
c_eps:     .double 1e-36
c_085:     .double 0.85
c_075:     .double 0.75
c_ten:     .double 10.0
c_1e_99:   .double 1e-99
c_0_1:     .double 0.1
c_0_6:     .double 0.6
c_0_3:     .double 0.3

#-----------------------------------------------------------------------
# macros
#-----------------------------------------------------------------------

.macro CHECK_BAD addr
	movsd \addr, %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jbe 90f
	comisd %xmm13, %xmm0
	jae 90f
	mov $1, %r10
90:
.endm

.macro COPY5 dst, src
	movsd \src+0(%rbp), %xmm0
	movsd %xmm0, \dst+0(%rbp)
	movsd \src+8(%rbp), %xmm0
	movsd %xmm0, \dst+8(%rbp)
	movsd \src+16(%rbp), %xmm0
	movsd %xmm0, \dst+16(%rbp)
	movsd \src+24(%rbp), %xmm0
	movsd %xmm0, \dst+24(%rbp)
	movsd \src+32(%rbp), %xmm0
	movsd %xmm0, \dst+32(%rbp)
.endm

.macro ZERO5 dst
	xorpd %xmm0, %xmm0
	movsd %xmm0, \dst+0(%rbp)
	movsd %xmm0, \dst+8(%rbp)
	movsd %xmm0, \dst+16(%rbp)
	movsd %xmm0, \dst+24(%rbp)
	movsd %xmm0, \dst+32(%rbp)
.endm

.macro HLL_MID idxFL, idxFR, idxUR, idxUL, idxOUT
	movsd \idxFL(%rbp), %xmm0
	mulsd 200(%rbp), %xmm0
	movsd \idxFR(%rbp), %xmm1
	mulsd 192(%rbp), %xmm1
	subsd %xmm1, %xmm0
	movsd \idxUR(%rbp), %xmm1
	subsd \idxUL(%rbp), %xmm1
	mulsd 368(%rbp), %xmm1
	addsd %xmm1, %xmm0
	divsd 360(%rbp), %xmm0
	movsd %xmm0, \idxOUT(%rbp)
.endm

.macro STARFLUX off, flbase, ucbase, starbase, sidx
	movsd \starbase+\off(%rbp), %xmm0
	subsd \ucbase+\off(%rbp), %xmm0
	mulsd \sidx(%rbp), %xmm0
	addsd \flbase+\off(%rbp), %xmm0
	movsd %xmm0, 320+\off(%rbp)
.endm

.macro RECON_VAR off
	mov 8(%rbp), %rax
	movsd \off(%rax), %xmm0
	movsd %xmm0, 32(%rbp)
	movsd \off+56(%rax), %xmm0
	movsd %xmm0, 40(%rbp)
	movsd \off+112(%rax), %xmm0
	movsd %xmm0, 48(%rbp)
	movsd \off+168(%rax), %xmm0
	movsd %xmm0, 56(%rbp)
	movsd \off+224(%rax), %xmm0
	movsd %xmm0, 64(%rbp)

	movsd 40(%rbp), %xmm0
	mulsd c_two(%rip), %xmm0
	movsd 32(%rbp), %xmm1
	subsd %xmm0, %xmm1
	addsd 48(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	mulsd c_13_12(%rip), %xmm1
	movsd %xmm1, 72(%rbp)

	movsd 40(%rbp), %xmm0
	mulsd c_four(%rip), %xmm0
	movsd 32(%rbp), %xmm1
	subsd %xmm0, %xmm1
	movsd 48(%rbp), %xmm0
	mulsd c_three(%rip), %xmm0
	addsd %xmm0, %xmm1
	mulsd %xmm1, %xmm1
	mulsd c_quarter(%rip), %xmm1
	addsd 72(%rbp), %xmm1
	movsd %xmm1, 80(%rbp)

	movsd 48(%rbp), %xmm0
	mulsd c_two(%rip), %xmm0
	movsd 40(%rbp), %xmm1
	subsd %xmm0, %xmm1
	addsd 56(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	mulsd c_13_12(%rip), %xmm1
	movsd %xmm1, 72(%rbp)

	movsd 40(%rbp), %xmm1
	subsd 56(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	mulsd c_quarter(%rip), %xmm1
	addsd 72(%rbp), %xmm1
	movsd %xmm1, 88(%rbp)

	movsd 56(%rbp), %xmm0
	mulsd c_two(%rip), %xmm0
	movsd 48(%rbp), %xmm1
	subsd %xmm0, %xmm1
	addsd 64(%rbp), %xmm1
	mulsd %xmm1, %xmm1
	mulsd c_13_12(%rip), %xmm1
	movsd %xmm1, 72(%rbp)

	movsd 48(%rbp), %xmm0
	mulsd c_three(%rip), %xmm0
	movsd 56(%rbp), %xmm1
	mulsd c_four(%rip), %xmm1
	subsd %xmm1, %xmm0
	addsd 64(%rbp), %xmm0
	mulsd %xmm0, %xmm0
	mulsd c_quarter(%rip), %xmm0
	addsd 72(%rbp), %xmm0
	movsd %xmm0, 96(%rbp)

	movsd 80(%rbp), %xmm0
	subsd 96(%rbp), %xmm0
	andpd abs_mask(%rip), %xmm0
	movsd %xmm0, 104(%rbp)

	movsd 80(%rbp), %xmm0
	addsd c_eps(%rip), %xmm0
	movsd 104(%rbp), %xmm1
	divsd %xmm0, %xmm1
	addsd c_one(%rip), %xmm1
	movsd %xmm1, 112(%rbp)

	movsd 88(%rbp), %xmm0
	addsd c_eps(%rip), %xmm0
	movsd 104(%rbp), %xmm1
	divsd %xmm0, %xmm1
	addsd c_one(%rip), %xmm1
	movsd %xmm1, 120(%rbp)

	movsd 96(%rbp), %xmm0
	addsd c_eps(%rip), %xmm0
	movsd 104(%rbp), %xmm1
	divsd %xmm0, %xmm1
	addsd c_one(%rip), %xmm1
	movsd %xmm1, 128(%rbp)

	movsd 112(%rbp), %xmm0
	mulsd c_0_1(%rip), %xmm0
	movsd %xmm0, 136(%rbp)
	movsd 120(%rbp), %xmm0
	mulsd c_0_6(%rip), %xmm0
	movsd %xmm0, 144(%rbp)
	movsd 128(%rbp), %xmm0
	mulsd c_0_3(%rip), %xmm0
	movsd %xmm0, 152(%rbp)
	movsd 136(%rbp), %xmm0
	addsd 144(%rbp), %xmm0
	addsd 152(%rbp), %xmm0
	movsd %xmm0, 160(%rbp)
	movsd 160(%rbp), %xmm1
	movsd 136(%rbp), %xmm0
	divsd %xmm1, %xmm0
	movsd %xmm0, 136(%rbp)
	movsd 144(%rbp), %xmm0
	divsd %xmm1, %xmm0
	movsd %xmm0, 144(%rbp)
	movsd 152(%rbp), %xmm0
	divsd %xmm1, %xmm0
	movsd %xmm0, 152(%rbp)

	movsd 112(%rbp), %xmm0
	mulsd c_0_3(%rip), %xmm0
	movsd %xmm0, 168(%rbp)
	movsd 120(%rbp), %xmm0
	mulsd c_0_6(%rip), %xmm0
	movsd %xmm0, 176(%rbp)
	movsd 128(%rbp), %xmm0
	mulsd c_0_1(%rip), %xmm0
	movsd %xmm0, 184(%rbp)
	movsd 168(%rbp), %xmm0
	addsd 176(%rbp), %xmm0
	addsd 184(%rbp), %xmm0
	movsd %xmm0, 192(%rbp)
	movsd 192(%rbp), %xmm1
	movsd 168(%rbp), %xmm0
	divsd %xmm1, %xmm0
	movsd %xmm0, 168(%rbp)
	movsd 176(%rbp), %xmm0
	divsd %xmm1, %xmm0
	movsd %xmm0, 176(%rbp)
	movsd 184(%rbp), %xmm0
	divsd %xmm1, %xmm0
	movsd %xmm0, 184(%rbp)

	movsd 32(%rbp), %xmm0
	mulsd c_two(%rip), %xmm0
	movsd 40(%rbp), %xmm1
	mulsd c_seven(%rip), %xmm1
	subsd %xmm1, %xmm0
	movsd 48(%rbp), %xmm1
	mulsd c_eleven(%rip), %xmm1
	addsd %xmm1, %xmm0
	divsd c_six(%rip), %xmm0
	movsd %xmm0, 200(%rbp)

	movsd 40(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	subsd %xmm0, %xmm1
	movsd 48(%rbp), %xmm0
	mulsd c_five(%rip), %xmm0
	addsd %xmm0, %xmm1
	movsd 56(%rbp), %xmm0
	mulsd c_two(%rip), %xmm0
	addsd %xmm0, %xmm1
	divsd c_six(%rip), %xmm1
	movsd %xmm1, 208(%rbp)

	movsd 48(%rbp), %xmm0
	mulsd c_two(%rip), %xmm0
	movsd 56(%rbp), %xmm1
	mulsd c_five(%rip), %xmm1
	addsd %xmm1, %xmm0
	subsd 64(%rbp), %xmm0
	divsd c_six(%rip), %xmm0
	movsd %xmm0, 216(%rbp)

	movsd 136(%rbp), %xmm0
	mulsd 200(%rbp), %xmm0
	movsd 144(%rbp), %xmm1
	mulsd 208(%rbp), %xmm1
	addsd %xmm1, %xmm0
	movsd 152(%rbp), %xmm1
	mulsd 216(%rbp), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 224(%rbp)

	movsd 32(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	subsd %xmm0, %xmm1
	movsd 40(%rbp), %xmm0
	mulsd c_five(%rip), %xmm0
	addsd %xmm0, %xmm1
	movsd 48(%rbp), %xmm0
	mulsd c_two(%rip), %xmm0
	addsd %xmm0, %xmm1
	divsd c_six(%rip), %xmm1
	movsd %xmm1, 232(%rbp)

	movsd 40(%rbp), %xmm0
	mulsd c_two(%rip), %xmm0
	movsd 48(%rbp), %xmm1
	mulsd c_five(%rip), %xmm1
	addsd %xmm1, %xmm0
	subsd 56(%rbp), %xmm0
	divsd c_six(%rip), %xmm0
	movsd %xmm0, 240(%rbp)

	movsd 48(%rbp), %xmm0
	mulsd c_eleven(%rip), %xmm0
	movsd 56(%rbp), %xmm1
	mulsd c_seven(%rip), %xmm1
	subsd %xmm1, %xmm0
	movsd 64(%rbp), %xmm1
	mulsd c_two(%rip), %xmm1
	addsd %xmm1, %xmm0
	divsd c_six(%rip), %xmm0
	movsd %xmm0, 248(%rbp)

	movsd 168(%rbp), %xmm0
	mulsd 232(%rbp), %xmm0
	movsd 176(%rbp), %xmm1
	mulsd 240(%rbp), %xmm1
	addsd %xmm1, %xmm0
	movsd 184(%rbp), %xmm1
	mulsd 248(%rbp), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 256(%rbp)

	movsd 0(%rbp), %xmm0
	movsd 224(%rbp), %xmm1
	mulsd %xmm0, %xmm1
	movsd c_one(%rip), %xmm2
	subsd %xmm0, %xmm2
	movsd 48(%rbp), %xmm3
	mulsd %xmm2, %xmm3
	addsd %xmm3, %xmm1
	movsd %xmm1, 264(%rbp)

	movsd 0(%rbp), %xmm0
	movsd 256(%rbp), %xmm1
	mulsd %xmm0, %xmm1
	movsd c_one(%rip), %xmm2
	subsd %xmm0, %xmm2
	movsd 48(%rbp), %xmm3
	mulsd %xmm2, %xmm3
	addsd %xmm3, %xmm1
	movsd %xmm1, 272(%rbp)

	movsd 264(%rbp), %xmm0
	subsd 48(%rbp), %xmm0
	movsd 48(%rbp), %xmm1
	subsd 272(%rbp), %xmm1
	mulsd %xmm1, %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	ja 80f
	movsd 48(%rbp), %xmm0
	movsd %xmm0, 264(%rbp)
	movsd %xmm0, 272(%rbp)
80:

	mov 24(%rbp), %rax
	movsd 264(%rbp), %xmm0
	movsd %xmm0, \off(%rax)
	mov 16(%rbp), %rax
	movsd 272(%rbp), %xmm0
	movsd %xmm0, \off(%rax)
.endm

#-----------------------------------------------------------------------
# function
#-----------------------------------------------------------------------

	.section .text
	.globl spark_faceflux
	.type spark_faceflux, @function
spark_faceflux:
	push %rbx
	push %rbp
	push %r12
	push %r13
	push %r14
	push %r15

	mov %rdi, %rbx
	mov %rcx, %r9
	movsd %xmm0, %xmm13
	movsd %xmm1, %xmm14
	movsd %xmm2, %xmm15
	movsd %xmm3, %xmm12

	lea 4(%rbx), %rax
	shl $3, %rax
	mov %rax, %r10
	lea 2(%rbx), %rax
	imul $56, %rax
	mov %rax, %r11
	mov %r10, %rax
	lea (%rax,%r11,2), %rax
	add $512, %rax
	add $15, %rax
	and $-16, %rax
	mov %rsp, %rcx
	sub %rax, %rsp
	mov %rsp, %rbp
	mov %rcx, 504(%rbp)
	lea 512(%rbp), %r12
	lea (%r12,%r10,1), %r13
	lea (%r13,%r11,1), %r14

#--------------------------- pass 1: flattening -------------------------
	lea 1(%rbx), %rcx
	mov $-2, %r15
L_pass1_loop:
	cmp %rcx, %r15
	jg L_pass1_done

	lea 4(%r15), %rax
	imul $56, %rax
	add %rsi, %rax

	movsd 88(%rax), %xmm0
	subsd -24(%rax), %xmm0
	andpd abs_mask(%rip), %xmm0
	movsd %xmm0, 0(%rbp)

	movsd 144(%rax), %xmm1
	subsd -80(%rax), %xmm1
	andpd abs_mask(%rip), %xmm1
	maxsd c_1e_99(%rip), %xmm1

	movsd 0(%rbp), %xmm0
	divsd %xmm1, %xmm0
	movsd %xmm0, 8(%rbp)

	movsd 40(%rax), %xmm1
	mulsd 32(%rax), %xmm1
	movsd 0(%rbp), %xmm0
	divsd %xmm1, %xmm0
	movsd %xmm0, 16(%rbp)

	movsd 64(%rax), %xmm0
	movsd -48(%rax), %xmm1
	comisd %xmm1, %xmm0
	jb L_p1_true
	movsd c_one(%rip), %xmm0
	jmp L_p1_store
L_p1_true:
	movsd c_085(%rip), %xmm0
	subsd 8(%rbp), %xmm0
	mulsd c_ten(%rip), %xmm0
	maxsd c_zero(%rip), %xmm0
	minsd c_one(%rip), %xmm0
	movsd %xmm0, 24(%rbp)

	movsd c_075(%rip), %xmm1
	subsd 16(%rbp), %xmm1
	mulsd c_two(%rip), %xmm1
	minsd c_one(%rip), %xmm1

	movsd 24(%rbp), %xmm0
	maxsd %xmm1, %xmm0
L_p1_store:
	lea 2(%r15), %r11
	imul $8, %r11
	movsd %xmm0, (%r12,%r11,1)

	inc %r15
	jmp L_pass1_loop
L_pass1_done:

#--------------------------- pass 2: reconstruction ----------------------
	mov $-1, %r15
L_pass2_loop:
	cmp %rbx, %r15
	jg L_pass2_done

	lea 1(%r15), %rax
	imul $8, %rax
	movsd (%r12,%rax,1), %xmm0
	lea 2(%r15), %rax
	imul $8, %rax
	movsd (%r12,%rax,1), %xmm1
	minsd %xmm1, %xmm0
	lea 3(%r15), %rax
	imul $8, %rax
	movsd (%r12,%rax,1), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, 0(%rbp)

	lea 2(%r15), %rax
	imul $56, %rax
	add %rsi, %rax
	mov %rax, 8(%rbp)

	lea 1(%r15), %rcx
	imul $56, %rcx
	lea (%r13,%rcx,1), %rax
	mov %rax, 16(%rbp)
	lea (%r14,%rcx,1), %rax
	mov %rax, 24(%rbp)

	RECON_VAR 0
	RECON_VAR 8
	RECON_VAR 16
	RECON_VAR 24
	RECON_VAR 32
	RECON_VAR 40
	RECON_VAR 48

	mov 16(%rbp), %rax
	movsd 0(%rax), %xmm0
	maxsd %xmm14, %xmm0
	movsd %xmm0, 0(%rax)
	movsd 32(%rax), %xmm0
	maxsd %xmm15, %xmm0
	movsd %xmm0, 32(%rax)

	mov 24(%rbp), %rax
	movsd 0(%rax), %xmm0
	maxsd %xmm14, %xmm0
	movsd %xmm0, 0(%rax)
	movsd 32(%rax), %xmm0
	maxsd %xmm15, %xmm0
	movsd %xmm0, 32(%rax)

	inc %r15
	jmp L_pass2_loop
L_pass2_done:

#--------------------------- pass 3: riemann + viscosity -----------------
	xor %r15, %r15
L_pass3_loop:
	cmp %rbx, %r15
	jg L_pass3_done

	mov %r14, %rdi
	mov %r15, %rax
	imul $56, %rax
	add %rax, %rdi

	mov %r13, %r11
	lea 1(%r15), %rax
	imul $56, %rax
	add %rax, %r11

	mov $0, %r10
	CHECK_BAD 0(%rdi)
	CHECK_BAD 0(%r11)
	CHECK_BAD 32(%rdi)
	CHECK_BAD 32(%r11)
	test %r10, %r10
	jnz L_p3_zero

	movsd 40(%rdi), %xmm0
	mulsd 32(%rdi), %xmm0
	divsd 0(%rdi), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, 0(%rbp)

	movsd 40(%r11), %xmm0
	mulsd 32(%r11), %xmm0
	divsd 0(%r11), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, 8(%rbp)

	movsd 8(%rdi), %xmm0
	mulsd %xmm0, %xmm0
	movsd 16(%rdi), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%rdi), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd 0(%rdi), %xmm0
	mulsd c_half(%rip), %xmm0
	addsd 48(%rdi), %xmm0
	movsd %xmm0, 16(%rbp)

	movsd 8(%r11), %xmm0
	mulsd %xmm0, %xmm0
	movsd 16(%r11), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%r11), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd 0(%r11), %xmm0
	mulsd c_half(%rip), %xmm0
	addsd 48(%r11), %xmm0
	movsd %xmm0, 24(%rbp)

	movsd 0(%rdi), %xmm0
	movsd %xmm0, 32(%rbp)
	movsd 0(%rdi), %xmm0
	mulsd 8(%rdi), %xmm0
	movsd %xmm0, 40(%rbp)
	movsd 0(%rdi), %xmm0
	mulsd 16(%rdi), %xmm0
	movsd %xmm0, 48(%rbp)
	movsd 0(%rdi), %xmm0
	mulsd 24(%rdi), %xmm0
	movsd %xmm0, 56(%rbp)
	movsd 16(%rbp), %xmm0
	movsd %xmm0, 64(%rbp)

	movsd 0(%r11), %xmm0
	movsd %xmm0, 72(%rbp)
	movsd 0(%r11), %xmm0
	mulsd 8(%r11), %xmm0
	movsd %xmm0, 80(%rbp)
	movsd 0(%r11), %xmm0
	mulsd 16(%r11), %xmm0
	movsd %xmm0, 88(%rbp)
	movsd 0(%r11), %xmm0
	mulsd 24(%r11), %xmm0
	movsd %xmm0, 96(%rbp)
	movsd 24(%rbp), %xmm0
	movsd %xmm0, 104(%rbp)

	movsd 40(%rbp), %xmm0
	movsd %xmm0, 112(%rbp)
	movsd 0(%rdi), %xmm0
	mulsd 8(%rdi), %xmm0
	mulsd 8(%rdi), %xmm0
	addsd 32(%rdi), %xmm0
	movsd %xmm0, 120(%rbp)
	movsd 0(%rdi), %xmm0
	mulsd 8(%rdi), %xmm0
	mulsd 16(%rdi), %xmm0
	movsd %xmm0, 128(%rbp)
	movsd 0(%rdi), %xmm0
	mulsd 8(%rdi), %xmm0
	mulsd 24(%rdi), %xmm0
	movsd %xmm0, 136(%rbp)
	movsd 16(%rbp), %xmm0
	addsd 32(%rdi), %xmm0
	mulsd 8(%rdi), %xmm0
	movsd %xmm0, 144(%rbp)

	movsd 80(%rbp), %xmm0
	movsd %xmm0, 152(%rbp)
	movsd 0(%r11), %xmm0
	mulsd 8(%r11), %xmm0
	mulsd 8(%r11), %xmm0
	addsd 32(%r11), %xmm0
	movsd %xmm0, 160(%rbp)
	movsd 0(%r11), %xmm0
	mulsd 8(%r11), %xmm0
	mulsd 16(%r11), %xmm0
	movsd %xmm0, 168(%rbp)
	movsd 0(%r11), %xmm0
	mulsd 8(%r11), %xmm0
	mulsd 24(%r11), %xmm0
	movsd %xmm0, 176(%rbp)
	movsd 24(%rbp), %xmm0
	addsd 32(%r11), %xmm0
	mulsd 8(%r11), %xmm0
	movsd %xmm0, 184(%rbp)

	movsd 8(%rdi), %xmm0
	subsd 0(%rbp), %xmm0
	movsd 8(%r11), %xmm1
	subsd 8(%rbp), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, 192(%rbp)

	movsd 8(%rdi), %xmm0
	addsd 0(%rbp), %xmm0
	movsd 8(%r11), %xmm1
	addsd 8(%rbp), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, 200(%rbp)

	test %r9, %r9
	jz L_p3_standard
	mov (%rdx,%r15,8), %rax
	lea 1(%r15), %rcx
	mov (%rdx,%rcx,8), %rcx
	or %rcx, %rax
	jz L_p3_standard

	movsd 192(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jbe L_p3_h_chkSR
	COPY5 320, 112
	jmp L_p3_flux_done
L_p3_h_chkSR:
	movsd 200(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jae L_p3_h_mid
	COPY5 320, 152
	jmp L_p3_flux_done
L_p3_h_mid:
	movsd 200(%rbp), %xmm0
	subsd 192(%rbp), %xmm0
	movsd %xmm0, 360(%rbp)
	movsd 200(%rbp), %xmm0
	mulsd 192(%rbp), %xmm0
	movsd %xmm0, 368(%rbp)
	HLL_MID 112,152,72,32,320
	HLL_MID 120,160,80,40,328
	HLL_MID 128,168,88,48,336
	HLL_MID 136,176,96,56,344
	HLL_MID 144,184,104,64,352
	jmp L_p3_flux_done

L_p3_standard:
	movsd 192(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jb L_p3_std_else
	COPY5 320, 112
	jmp L_p3_flux_done
L_p3_std_else:
	movsd 0(%r11), %xmm0
	mulsd 8(%r11), %xmm0
	movsd 200(%rbp), %xmm1
	subsd 8(%r11), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 224(%rbp)

	movsd 0(%rdi), %xmm0
	mulsd 8(%rdi), %xmm0
	movsd 192(%rbp), %xmm1
	subsd 8(%rdi), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 232(%rbp)

	movsd 224(%rbp), %xmm0
	subsd 232(%rbp), %xmm0
	addsd 32(%rdi), %xmm0
	subsd 32(%r11), %xmm0
	movsd %xmm0, 240(%rbp)

	movsd 0(%r11), %xmm0
	movsd 200(%rbp), %xmm1
	subsd 8(%r11), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 248(%rbp)

	movsd 0(%rdi), %xmm0
	movsd 192(%rbp), %xmm1
	subsd 8(%rdi), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 264(%rbp)

	movsd 248(%rbp), %xmm1
	subsd 264(%rbp), %xmm1
	movsd %xmm1, 256(%rbp)

	movsd 240(%rbp), %xmm0
	divsd 256(%rbp), %xmm0
	movsd %xmm0, 208(%rbp)

	movsd 208(%rbp), %xmm0
	subsd 8(%rdi), %xmm0
	mulsd 264(%rbp), %xmm0
	addsd 32(%rdi), %xmm0
	movsd %xmm0, 216(%rbp)

	movsd 208(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jb L_p3_qs_neg

	movsd 192(%rbp), %xmm0
	subsd 8(%rdi), %xmm0
	movsd 192(%rbp), %xmm1
	subsd 208(%rbp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 272(%rbp)

	movsd 0(%rdi), %xmm0
	mulsd 272(%rbp), %xmm0
	movsd %xmm0, 280(%rbp)
	movsd 280(%rbp), %xmm0
	mulsd 208(%rbp), %xmm0
	movsd %xmm0, 288(%rbp)
	movsd 0(%rdi), %xmm0
	mulsd 16(%rdi), %xmm0
	mulsd 272(%rbp), %xmm0
	movsd %xmm0, 296(%rbp)
	movsd 0(%rdi), %xmm0
	mulsd 24(%rdi), %xmm0
	mulsd 272(%rbp), %xmm0
	movsd %xmm0, 304(%rbp)
	movsd 16(%rbp), %xmm0
	mulsd 272(%rbp), %xmm0
	movsd 216(%rbp), %xmm1
	mulsd 208(%rbp), %xmm1
	movsd 32(%rdi), %xmm2
	mulsd 8(%rdi), %xmm2
	subsd %xmm2, %xmm1
	movsd 192(%rbp), %xmm2
	subsd 208(%rbp), %xmm2
	divsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 312(%rbp)

	STARFLUX 0, 112, 32, 280, 192
	STARFLUX 8, 112, 32, 280, 192
	STARFLUX 16, 112, 32, 280, 192
	STARFLUX 24, 112, 32, 280, 192
	STARFLUX 32, 112, 32, 280, 192
	jmp L_p3_flux_done

L_p3_qs_neg:
	movsd 200(%rbp), %xmm0
	xorpd %xmm1, %xmm1
	comisd %xmm1, %xmm0
	jb L_p3_use_physR

	movsd 200(%rbp), %xmm0
	subsd 8(%r11), %xmm0
	movsd 200(%rbp), %xmm1
	subsd 208(%rbp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 272(%rbp)

	movsd 0(%r11), %xmm0
	mulsd 272(%rbp), %xmm0
	movsd %xmm0, 280(%rbp)
	movsd 280(%rbp), %xmm0
	mulsd 208(%rbp), %xmm0
	movsd %xmm0, 288(%rbp)
	movsd 0(%r11), %xmm0
	mulsd 16(%r11), %xmm0
	mulsd 272(%rbp), %xmm0
	movsd %xmm0, 296(%rbp)
	movsd 0(%r11), %xmm0
	mulsd 24(%r11), %xmm0
	mulsd 272(%rbp), %xmm0
	movsd %xmm0, 304(%rbp)
	movsd 24(%rbp), %xmm0
	mulsd 272(%rbp), %xmm0
	movsd 216(%rbp), %xmm1
	mulsd 208(%rbp), %xmm1
	movsd 32(%r11), %xmm2
	mulsd 8(%r11), %xmm2
	subsd %xmm2, %xmm1
	movsd 200(%rbp), %xmm2
	subsd 208(%rbp), %xmm2
	divsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 312(%rbp)

	STARFLUX 0, 152, 72, 280, 200
	STARFLUX 8, 152, 72, 280, 200
	STARFLUX 16, 152, 72, 280, 200
	STARFLUX 24, 152, 72, 280, 200
	STARFLUX 32, 152, 72, 280, 200
	jmp L_p3_flux_done

L_p3_use_physR:
	COPY5 320, 152
	jmp L_p3_flux_done

L_p3_zero:
	ZERO5 320

L_p3_flux_done:
	mov %r15, %rax
	add $3, %rax
	imul $56, %rax
	add %rsi, %rax
	mov %rax, 376(%rbp)
	mov %r15, %rax
	add $4, %rax
	imul $56, %rax
	add %rsi, %rax
	mov %rax, 384(%rbp)

	mov 376(%rbp), %rax
	mov 384(%rbp), %rcx
	movsd 8(%rax), %xmm0
	subsd 8(%rcx), %xmm0
	xorpd %xmm1, %xmm1
	maxsd %xmm1, %xmm0
	mulsd %xmm12, %xmm0
	movsd %xmm0, 392(%rbp)

	movsd 0(%rax), %xmm0
	movsd 0(%rcx), %xmm1
	subsd %xmm1, %xmm0
	mulsd 392(%rbp), %xmm0
	addsd 320(%rbp), %xmm0
	movsd %xmm0, 320(%rbp)

	movsd 0(%rax), %xmm0
	mulsd 8(%rax), %xmm0
	movsd 0(%rcx), %xmm1
	mulsd 8(%rcx), %xmm1
	subsd %xmm1, %xmm0
	mulsd 392(%rbp), %xmm0
	addsd 328(%rbp), %xmm0
	movsd %xmm0, 328(%rbp)

	movsd 0(%rax), %xmm0
	mulsd 16(%rax), %xmm0
	movsd 0(%rcx), %xmm1
	mulsd 16(%rcx), %xmm1
	subsd %xmm1, %xmm0
	mulsd 392(%rbp), %xmm0
	addsd 336(%rbp), %xmm0
	movsd %xmm0, 336(%rbp)

	movsd 0(%rax), %xmm0
	mulsd 24(%rax), %xmm0
	movsd 0(%rcx), %xmm1
	mulsd 24(%rcx), %xmm1
	subsd %xmm1, %xmm0
	mulsd 392(%rbp), %xmm0
	addsd 344(%rbp), %xmm0
	movsd %xmm0, 344(%rbp)

	movsd 8(%rax), %xmm0
	mulsd %xmm0, %xmm0
	movsd 16(%rax), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%rax), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd 0(%rax), %xmm0
	mulsd c_half(%rip), %xmm0
	addsd 48(%rax), %xmm0
	movsd %xmm0, 224(%rbp)

	movsd 8(%rcx), %xmm0
	mulsd %xmm0, %xmm0
	movsd 16(%rcx), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%rcx), %xmm1
	mulsd %xmm1, %xmm1
	addsd %xmm1, %xmm0
	mulsd 0(%rcx), %xmm0
	mulsd c_half(%rip), %xmm0
	addsd 48(%rcx), %xmm0
	movsd %xmm0, 232(%rbp)

	movsd 224(%rbp), %xmm0
	subsd 232(%rbp), %xmm0
	mulsd 392(%rbp), %xmm0
	addsd 352(%rbp), %xmm0
	movsd %xmm0, 352(%rbp)

	mov %r15, %rax
	imul $40, %rax
	add %r8, %rax
	movsd 320(%rbp), %xmm0
	movsd %xmm0, 0(%rax)
	movsd 328(%rbp), %xmm0
	movsd %xmm0, 8(%rax)
	movsd 336(%rbp), %xmm0
	movsd %xmm0, 16(%rax)
	movsd 344(%rbp), %xmm0
	movsd %xmm0, 24(%rax)
	movsd 352(%rbp), %xmm0
	movsd %xmm0, 32(%rax)

	inc %r15
	jmp L_pass3_loop
L_pass3_done:

	mov 504(%rbp), %rsp
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbp
	pop %rbx
	ret

	.size spark_faceflux, .-spark_faceflux
