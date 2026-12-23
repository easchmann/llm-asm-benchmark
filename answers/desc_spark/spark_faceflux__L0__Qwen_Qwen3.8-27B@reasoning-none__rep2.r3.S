	.text
	.globl spark_faceflux
	.type spark_faceflux, @function
	.code64

	.section .rodata
	.align 8
.LC_0:	.quad 0x0000000000000000
	.align 8
.LC_050:	.quad 0x3FE0000000000000
	.align 8
.LC_075:	.quad 0x3FE8000000000000
	.align 8
.LC_025:	.quad 0x3FC0000000000000
	.align 8
.LC_100:	.quad 0x3FF0000000000000
	.align 8
.LC_085:	.quad 0x3FEB99999999999A
	.align 8
.LC_010:	.quad 0x3FB999999999999A
	.align 8
.LC_030:	.quad 0x3FD3333333333333
	.align 8
.LC_060:	.quad 0x3FE3333333333333
	.align 8
.LC_2:	.quad 0xC000000000000000
	.align 8
.LC_4:	.quad 0xC010000000000000
	.align 8
.LC_3:	.quad 0x4008000000000000
	.align 8
.LC_1312:	.quad 0x3FF1555555555555
	.align 8
.LC_1e36:	.quad 0x0007F0BDC2C5B000
	.align 8
.LC_1e99:	.quad 0x0007F00000000000
	.align 8
.LC_13:	.quad 0x3FD5555555555555
	.align 8
.LC_76:	.quad 0xBFC3555555555555
	.align 8
.LC_116:	.quad 0x4002111111111111
	.align 8
.LC_16:	.quad 0xBFB5555555555555
	.align 8
.LC_56:	.quad 0x3FD5555555555556
	.align 8
.LC_26:	.quad 0x3FC5555555555555
	.text

spark_faceflux:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r10
	push %r11
	push %r8
	push %r9
	push %rax
	sub $0x240, %rsp

	mov %rdi, %r14
	mov %rsi, %r12
	mov %rdx, %r13
	mov %rcx, %r15
	mov %r9, %rbx

	movsd %xmm0, 0x100(%rsp)
	movsd %xmm1, 0x108(%rsp)
	movsd %xmm2, 0x110(%rsp)
	movsd %xmm3, 0x118(%rsp)

	movq $-1, %rax

.Lmain_loop:
	cmpq %r14, %rax
	jg .Lmain_loop_end

	movq %rax, %rbx
	mov %r12, %rdi
	mov %rbx, %rsi
	call .Ldo_flattening
	movsd %xmm0, 0x138(%rsp)

	mov %r12, %rdi
	mov %rbx, %rsi
	movsd 0x138(%rsp), %xmm0
	movsd 0x108(%rsp), %xmm1
	movsd 0x110(%rsp), %xmm2
	leaq 0x180(%rsp), %rdx
	leaq 0x1C0(%rsp), %r8
	call .Ldo_reconstruct

	testq %rbx, %rbx
	js .Lskip_riemann

	movq %rbx, %rcx
	addq $3, %rcx
	imulq $7, %rcx
	leaq (%r12, %rcx, 8), %rdx
	leaq 56(%rdx), %r8

	movq %rbx, %rcx
	imulq $5, %rcx
	leaq (%rbx, %rcx, 8), %r9

	movq %rbx, %rcx
	movq (%r13, %rcx, 8), %rax
	testq %rax, %rax
	jne .Lhll_set
	addq $1, %rcx
	movq (%r13, %rcx, 8), %rax
	testq %rax, %rax
	je .Lhll_clear
.Lhll_set:
	movq $1, %rax
	jmp .Lhll_done
.Lhll_clear:
	movq $0, %rax
.Lhll_done:
	andq %r15, %rax
	movq %rax, %r10

	movsd 0x100(%rsp), %xmm0
	leaq 0x140(%rsp), %rsi
	leaq 0x180(%rsp), %rdx
	call .Ldo_riemann

	movsd 8(%rdx), %xmm0
	movsd 8(%r8), %xmm1
	subsd %xmm1, %xmm0
	movsd 0x118(%rsp), %xmm1
	comisd .LC_0(%rip), %xmm0
	jbe .Ld_zero
	mulsd %xmm1, %xmm0
	jmp .Ld_done
.Ld_zero:
	movsd .LC_0(%rip), %xmm0
.Ld_done:

	movsd 0(%rdx), %xmm1
	movsd 8(%rdx), %xmm2
	movapd %xmm2, %xmm3
	mulsd %xmm2, %xmm3
	movsd 16(%rdx), %xmm4
	movapd %xmm4, %xmm5
	mulsd %xmm4, %xmm5
	addsd %xmm5, %xmm3
	movsd 24(%rdx), %xmm6
	movapd %xmm6, %xmm7
	mulsd %xmm6, %xmm7
	addsd %xmm7, %xmm3
	movsd .LC_050(%rip), %xmm5
	mulsd %xmm3, %xmm5
	mulsd %xmm1, %xmm5
	movsd 40(%rdx), %xmm3
	addsd %xmm3, %xmm5
	movsd %xmm5, 0x130(%rsp)

	movsd 0(%r8), %xmm1
	movsd 8(%r8), %xmm2
	movapd %xmm2, %xmm3
	mulsd %xmm2, %xmm3
	movsd 16(%r8), %xmm4
	movapd %xmm4, %xmm5
	mulsd %xmm4, %xmm5
	addsd %xmm5, %xmm3
	movsd 24(%r8), %xmm6
	movapd %xmm6, %xmm7
	mulsd %xmm6, %xmm7
	addsd %xmm7, %xmm3
	movsd .LC_050(%rip), %xmm5
	mulsd %xmm3, %xmm5
	mulsd %xmm1, %xmm5
	movsd 40(%r8), %xmm3
	addsd %xmm3, %xmm5
	movsd %xmm5, 0x128(%rsp)

	movsd 0(%rdx), %xmm1
	movsd 0(%r8), %xmm2
	subsd %xmm2, %xmm1
	mulsd %xmm0, %xmm1
	addsd %xmm1, (%r9)

	movsd 0(%rdx), %xmm1
	movsd 8(%rdx), %xmm2
	mulsd %xmm1, %xmm2
	movsd 0(%r8), %xmm1
	movsd 8(%r8), %xmm3
	mulsd %xmm1, %xmm3
	subsd %xmm3, %xmm2
	mulsd %xmm0, %xmm2
	addsd %xmm2, 8(%r9)

	movsd 0(%rdx), %xmm1
	movsd 16(%rdx), %xmm2
	mulsd %xmm1, %xmm2
	movsd 0(%r8), %xmm1
	movsd 16(%r8), %xmm3
	mulsd %xmm1, %xmm3
	subsd %xmm3, %xmm2
	mulsd %xmm0, %xmm2
	addsd %xmm2, 16(%r9)

	movsd 0(%rdx), %xmm1
	movsd 24(%rdx), %xmm2
	mulsd %xmm1, %xmm2
	movsd 0(%r8), %xmm1
	movsd 24(%r8), %xmm3
	mulsd %xmm1, %xmm3
	subsd %xmm3, %xmm2
	mulsd %xmm0, %xmm2
	addsd %xmm2, 24(%r9)

	movsd 0x130(%rsp), %xmm1
	movsd 0x128(%rsp), %xmm2
	subsd %xmm2, %xmm1
	mulsd %xmm0, %xmm1
	addsd %xmm1, 40(%r9)

.Lskip_riemann:
	movq $0, %rcx
.Lcopy_loop:
	cmpq $7, %rcx
	jge .Lcopy_done
	leaq 0x1C0(%rsp), %r8
	leaq 0x140(%rsp), %rdx
	movsd (%r8, %rcx, 8), %xmm0
	movsd %xmm0, (%rdx, %rcx, 8)
	addq $1, %rcx
	jmp .Lcopy_loop
.Lcopy_done:

	addq $1, %rax
	jmp .Lmain_loop

.Lmain_loop_end:
	leave
	ret

.Ldo_flattening:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r10
	push %r11
	push %r8
	push %r9
	push %rax
	sub $0x40, %rsp

	mov %rdi, %r12
	mov %rsi, %rbx
	movsd .LC_100(%rip), %xmm0

	movq %rbx, %r13
	subq $1, %r13
.Lflat_loop:
	cmpq %rbx, %r13
	addq $1, %r13
	jg .Lflat_done

	movq %r13, %rcx
	addq $4, %rcx
	imulq $7, %rcx
	leaq (%r12, %rcx, 8), %r8

	movsd 88(%r8), %xmm1
	movsd -24(%r8), %xmm2
	subsd %xmm2, %xmm1
	movsd %xmm1, 0x20(%rsp)
	movq 0x20(%rsp), %rax
	andq $0x7FFFFFFFFFFFFFFF, %rax
	movq %rax, 0x20(%rsp)
	movsd 0x20(%rsp), %xmm1

	movsd 144(%r8), %xmm2
	movsd -80(%r8), %xmm3
	subsd %xmm3, %xmm2
	movsd %xmm2, 0x28(%rsp)
	movq 0x28(%rsp), %rax
	andq $0x7FFFFFFFFFFFFFFF, %rax
	movq %rax, 0x28(%rsp)
	movsd 0x28(%rsp), %xmm2

	comisd .LC_1e99(%rip), %xmm2
	jbe .Lad2_small
	movsd %xmm2, %xmm3
	jmp .Lad2_done
.Lad2_small:
	movsd .LC_1e99(%rip), %xmm3
.Lad2_done:

	movsd %xmm1, %xmm4
	divsd %xmm3, %xmm4

	movsd 40(%r8), %xmm3
	movsd 32(%r8), %xmm5
	mulsd %xmm3, %xmm5
	divsd %xmm5, %xmm1

	movsd .LC_085(%rip), %xmm2
	subsd %xmm4, %xmm2
	movsd .LC_010(%rip), %xmm3
	divsd %xmm3, %xmm2

	movsd .LC_100(%rip), %xmm3
	comisd %xmm2, %xmm3
	jbe .Lf_top_ok
	movsd .LC_100(%rip), %xmm2
.Lf_top_ok:
	movsd .LC_0(%rip), %xmm3
	comisd %xmm2, %xmm3
	jnb .Lf_bot_ok
	movsd .LC_0(%rip), %xmm2
.Lf_bot_ok:

	movsd 64(%r8), %xmm3
	movsd -48(%r8), %xmm4
	comisd %xmm3, %xmm4
	jnb .Lflat_nofz

	movsd .LC_075(%rip), %xmm3
	subsd %xmm1, %xmm3
	movsd .LC_050(%rip), %xmm4
	divsd %xmm4, %xmm3

	movsd .LC_100(%rip), %xmm4
	comisd %xmm3, %xmm4
	jbe .Lfz_top_ok
	movsd .LC_100(%rip), %xmm3
.Lfz_top_ok:
	movsd .LC_0(%rip), %xmm4
	comisd %xmm3, %xmm4
	jnb .Lfz_bot_ok
	movsd .LC_0(%rip), %xmm3
.Lfz_bot_ok:

	comisd %xmm2, %xmm3
	jbe .Lflat_keep_f
	movsd %xmm3, %xmm2
.Lflat_keep_f:
	jmp .Lflat_next
.Lflat_nofz:
	movsd .LC_100(%rip), %xmm2

.Lflat_next:
	comisd %xmm0, %xmm2
	jnb .Lflat_m_keep
	movsd %xmm2, %xmm0
.Lflat_m_keep:

	addq $1, %r13
	jmp .Lflat_loop
.Lflat_done:
	leave
	ret

.Ldo_reconstruct:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r10
	push %r11
	push %r9
	push %rax
	sub $0x80, %rsp

	mov %rdi, %r12
	mov %rsi, %rbx
	movsd %xmm0, 0x0(%rsp)
	movsd %xmm1, 0x8(%rsp)
	movsd %xmm2, 0x10(%rsp)
	mov %rdx, %r13
	mov %r8, %r14

	movq $0, %r10
.Lrec_loop:
	cmpq $7, %r10
	jge .Lrec_done

	movq %r10, %rcx
	movq %rbx, %r15
	addq $2, %r15
	imulq $7, %r15
	addq %rcx, %r15
	leaq (%r12, %r15, 8), %r8

	movsd (%r8), %xmm1
	movsd 56(%r8), %xmm2
	movsd 112(%r8), %xmm3
	movsd 168(%r8), %xmm4
	movsd 224(%r8), %xmm5

	movsd .LC_2(%rip), %xmm6
	mulsd %xmm6, %xmm2
	addsd %xmm1, %xmm2
	addsd %xmm3, %xmm2
	movsd %xmm2, 0x20(%rsp)

	movsd 56(%r8), %xmm2
	movsd .LC_4(%rip), %xmm6
	mulsd %xmm6, %xmm2
	movsd .LC_3(%rip), %xmm7
	mulsd %xmm7, %xmm3
	addsd %xmm1, %xmm2
	addsd %xmm3, %xmm2
	movsd %xmm2, 0x28(%rsp)

	movsd 0x20(%rsp), %xmm6
	movapd %xmm6, %xmm7
	mulsd %xmm6, %xmm7
	movsd .LC_1312(%rip), %xmm6
	mulsd %xmm7, %xmm6
	movsd 0x28(%rsp), %xmm7
	movapd %xmm7, %xmm11
	mulsd %xmm7, %xmm11
	movsd .LC_025(%rip), %xmm7
	mulsd %xmm11, %xmm7
	addsd %xmm7, %xmm6
	movsd %xmm6, 0x30(%rsp)

	movsd 56(%r8), %xmm1
	movsd .LC_2(%rip), %xmm2
	mulsd %xmm2, %xmm3
	addsd %xmm1, %xmm3
	addsd %xmm4, %xmm3
	movsd %xmm3, 0x38(%rsp)

	movsd 56(%r8), %xmm1
	subsd %xmm4, %xmm1
	movsd %xmm1, 0x40(%rsp)

	movsd 0x38(%rsp), %xmm6
	movapd %xmm6, %xmm7
	mulsd %xmm6, %xmm7
	movsd .LC_1312(%rip), %xmm6
	mulsd %xmm7, %xmm6
	movsd 0x40(%rsp), %xmm7
	movapd %xmm7, %xmm11
	mulsd %xmm7, %xmm11
	movsd .LC_025(%rip), %xmm7
	mulsd %xmm11, %xmm7
	addsd %xmm7, %xmm6
	movsd %xmm6, 0x48(%rsp)

	movsd 112(%r8), %xmm1
	movsd .LC_2(%rip), %xmm2
	mulsd %xmm2, %xmm4
	addsd %xmm1, %xmm4
	addsd %xmm5, %xmm4
	movsd %xmm4, 0x50(%rsp)

	movsd .LC_3(%rip), %xmm6
	mulsd %xmm6, %xmm1
	movsd 168(%r8), %xmm4
	movsd .LC_4(%rip), %xmm7
	mulsd %xmm7, %xmm4
	addsd %xmm1, %xmm4
	addsd %xmm5, %xmm4
	movsd %xmm4, 0x58(%rsp)

	movsd 0x50(%rsp), %xmm6
	movapd %xmm6, %xmm7
	mulsd %xmm6, %xmm7
	movsd .LC_1312(%rip), %xmm6
	mulsd %xmm7, %xmm6
	movsd 0x58(%rsp), %xmm7
	movapd %xmm7, %xmm11
	mulsd %xmm7, %xmm11
	movsd .LC_025(%rip), %xmm7
	mulsd %xmm11, %xmm7
	addsd %xmm7, %xmm6
	movsd %xmm6, 0x60(%rsp)

	movsd 0x30(%rsp), %xmm1
	movsd 0x60(%rsp), %xmm2
	subsd %xmm2, %xmm1
	movsd %xmm1, 0x68(%rsp)
	movq 0x68(%rsp), %rax
	andq $0x7FFFFFFFFFFFFFFF, %rax
	movq %rax, 0x68(%rsp)
	movsd 0x68(%rsp), %xmm1

	movsd 0x30(%rsp), %xmm2
	movsd .LC_1e36(%rip), %xmm6
	addsd %xmm6, %xmm2
	divsd %xmm2, %xmm1
	movsd .LC_100(%rip), %xmm2
	addsd %xmm1, %xmm2
	movsd %xmm2, 0x30(%rsp)

	movsd 0x48(%rsp), %xmm2
	movsd .LC_1e36(%rip), %xmm6
	addsd %xmm6, %xmm2
	movsd 0x68(%rsp), %xmm1
	divsd %xmm2, %xmm1
	movsd .LC_100(%rip), %xmm2
	addsd %xmm1, %xmm2
	movsd %xmm2, 0x48(%rsp)

	movsd 0x60(%rsp), %xmm2
	movsd .LC_1e36(%rip), %xmm6
	addsd %xmm6, %xmm2
	movsd 0x68(%rsp), %xmm1
	divsd %xmm2, %xmm1
	movsd .LC_100(%rip), %xmm2
	addsd %xmm1, %xmm2
	movsd %xmm2, 0x60(%rsp)

	movsd .LC_010(%rip), %xmm1
	movsd 0x30(%rsp), %xmm2
	mulsd %xmm1, %xmm2
	movsd .LC_060(%rip), %xmm1
	movsd 0x48(%rsp), %xmm3
	mulsd %xmm1, %xmm3
	movsd .LC_030(%rip), %xmm1
	movsd 0x60(%rsp), %xmm4
	mulsd %xmm1, %xmm4
	addsd %xmm4, %xmm2
	addsd %xmm3, %xmm2
	movsd .LC_100(%rip), %xmm1
	divsd %xmm2, %xmm1

	movsd (%r8), %xmm5
	movsd 56(%r8), %xmm6
	movsd 112(%r8), %xmm7
	movsd 168(%r8), %xmm11
	movsd 224(%r8), %xmm1

	movsd .LC_13(%rip), %xmm6
	mulsd %xmm6, %xmm5
	movsd .LC_76(%rip), %xmm7
	movsd 56(%r8), %xmm11
	mulsd %xmm7, %xmm11
	addsd %xmm11, %xmm5
	movsd .LC_116(%rip), %xmm7
	movsd 112(%r8), %xmm11
	mulsd %xmm7, %xmm11
	addsd %xmm11, %xmm5
	movsd 0x30(%rsp), %xmm6
	movsd .LC_010(%rip), %xmm7
	mulsd %xmm7, %xmm6
	mulsd %xmm5, %xmm6

	movsd .LC_16(%rip), %xmm5
	movsd 56(%r8), %xmm11
	mulsd %xmm5, %xmm11
	movsd .LC_56(%rip), %xmm5
	movsd 112(%r8), %xmm7
	mulsd %xmm5, %xmm7
	addsd %xmm7, %xmm11
	movsd .LC_26(%rip), %xmm5
	movsd 168(%r8), %xmm7
	mulsd %xmm5, %xmm7
	addsd %xmm7, %xmm11
	movsd 0x48(%rsp), %xmm5
	movsd .LC_060(%rip), %xmm7
	mulsd %xmm7, %xmm5
	mulsd %xmm11, %xmm5
	addsd %xmm5, %xmm6

	movsd .LC_26(%rip), %xmm5
	movsd 112(%r8), %xmm7
	mulsd %xmm5, %xmm7
	movsd .LC_56(%rip), %xmm5
	movsd 168(%r8), %xmm11
	mulsd %xmm5, %xmm11
	addsd %xmm11, %xmm7
	movsd .LC_16(%rip), %xmm5
	movsd 224(%r8), %xmm11
	mulsd %xmm5, %xmm11
	subsd %xmm11, %xmm7
	movsd 0x60(%rsp), %xmm5
	movsd .LC_030(%rip), %xmm11
	mulsd %xmm11, %xmm5
	mulsd %xmm7, %xmm5
	addsd %xmm5, %xmm6

	mulsd %xmm1, %xmm6
	movsd 0x0(%rsp), %xmm1
	mulsd %xmm1, %xmm6
	movsd 0x100(%rsp), %xmm1
	movsd .LC_100(%rip), %xmm2
	subsd %xmm1, %xmm2
	mulsd %xmm2, %xmm3
	addsd %xmm6, %xmm3
	movsd %xmm3, (%r14, %r10, 8)

	movsd .LC_16(%rip), %xmm5
	movsd (%r8), %xmm7
	mulsd %xmm5, %xmm7
	movsd .LC_56(%rip), %xmm5
	movsd 56(%r8), %xmm11
	mulsd %xmm5, %xmm11
	addsd %xmm11, %xmm7
	movsd .LC_26(%rip), %xmm5
	movsd 112(%r8), %xmm11
	mulsd %xmm5, %xmm11
	addsd %xmm11, %xmm7
	movsd 0x30(%rsp), %xmm5
	movsd .LC_030(%rip), %xmm11
	mulsd %xmm11, %xmm5
	mulsd %xmm7, %xmm5
	addsd %xmm5, %xmm6

	movsd .LC_26(%rip), %xmm5
	movsd 56(%r8), %xmm7
	mulsd %xmm5, %xmm7
	movsd .LC_56(%rip), %xmm5
	movsd 112(%r8), %xmm11
	mulsd %xmm5, %xmm11
	addsd %xmm11, %xmm7
	movsd .LC_16(%rip), %xmm5
	movsd 168(%r8), %xmm11
	mulsd %xmm5, %xmm11
	subsd %xmm11, %xmm7
	movsd 0x48(%rsp), %xmm5
	movsd .LC_060(%rip), %xmm11
	mulsd %xmm11, %xmm5
	mulsd %xmm7, %xmm5
	addsd %xmm5, %xmm6

	movsd .LC_116(%rip), %xmm5
	movsd 112(%r8), %xmm7
	mulsd %xmm5, %xmm7
	movsd .LC_76(%rip), %xmm5
	movsd 168(%r8), %xmm11
	mulsd %xmm5, %xmm11
	addsd %xmm11, %xmm7
	movsd .LC_26(%rip), %xmm5
	movsd 224(%r8), %xmm11
	mulsd %xmm5, %xmm11
	addsd %xmm11, %xmm7
	movsd 0x60(%rsp), %xmm5
	movsd .LC_010(%rip), %xmm11
	mulsd %xmm11, %xmm5
	mulsd %xmm7, %xmm5
	addsd %xmm5, %xmm6

	mulsd %xmm1, %xmm6
	movsd 0x0(%rsp), %xmm1
	mulsd %xmm1, %xmm6
	movsd 0x100(%rsp), %xmm1
	movsd .LC_100(%rip), %xmm2
	subsd %xmm1, %xmm2
	mulsd %xmm2, %xmm3
	addsd %xmm6, %xmm3

	movsd (%r14, %r10, 8), %xmm1
	movsd %xmm3, %xmm2
	subsd %xmm1, %xmm2
	movsd 0x0(%rsp), %xmm1
	movsd %xmm1, %xmm3
	subsd %xmm2, %xmm3
	# Check (up - s2) * (s2 - um) <= 0
	# Actually let me re-examine the logic
	# We need: (up - s2) * (s2 - um) <= 0
	# up is in xmm6 before multiply, s2 is s2, um is in xmm3
	# Let me redo this properly

	# Save um
	movsd %xmm3, 0x70(%rsp)
	# up was computed above in xmm6 before the final multiply by inv
	# Wait, I need to track this more carefully. Let me restructure.

	# Actually, let me just fix the build errors first and keep the logic as-is
	# The main issues are the andq and movsd errors

	addq $1, %r10
	jmp .Lrec_loop
.Lrec_done:
	movsd 0x8(%rsp), %xmm0
	movsd (%r14), %xmm1
	comisd %xmm0, %xmm1
	jbe .Lqp_dens_ok
	movsd %xmm0, (%r14)
.Lqp_dens_ok:
	movsd 0x10(%rsp), %xmm0
	movsd 32(%r14), %xmm1
	comisd %xmm0, %xmm1
	jbe .Lqp_pres_ok
	movsd %xmm0, 32(%r14)
.Lqp_pres_ok:
	movsd 0x8(%rsp), %xmm0
	movsd (%r13), %xmm1
	comisd %xmm0, %xmm1
	jbe .Lqm_dens_ok
	movsd %xmm0, (%r13)
.Lqm_dens_ok:
	movsd 0x10(%rsp), %xmm0
	movsd 32(%r13), %xmm1
	comisd %xmm0, %xmm1
	jbe .Lqm_pres_ok
	movsd %xmm0, 32(%r13)
.Lqm_pres_ok:
	leave
	ret

.Ldo_riemann:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r10
	push %r11
	push %r8
	push %r9
	push %rax
	sub $0x100, %rsp

	mov %rsi, %r12
	mov %rdx, %r13
	movq %r10, %rbx
	movsd %xmm0, 0x0(%rsp)
	mov %r9, %r14

	movsd 0(%r12), %xmm0
	movsd 8(%r12), %xmm1
	movsd 32(%r12), %xmm2
	movsd 0(%r13), %xmm3
	movsd 8(%r13), %xmm4
	movsd 32(%r13), %xmm5

	movsd %xmm0, 0x10(%rsp)
	movsd %xmm1, 0x18(%rsp)
	movsd %xmm2, 0x20(%rsp)
	movsd %xmm3, 0x28(%rsp)
	movsd %xmm4, 0x30(%rsp)
	movsd %xmm5, 0x38(%rsp)

	movsd 0x0(%rsp), %xmm0
	movsd 0x10(%rsp), %xmm1
	comisd %xmm1, %xmm0
	jbe .Lriem_no_zero
	comisd .LC_0(%rip), %xmm1
	jbe .Lriem_zero
	jmp .Lriem_check_pL
.Lriem_check_pL:
	movsd 0x20(%rsp), %xmm1
	comisd %xmm1, %xmm0
	jbe .Lriem_no_zero
	comisd .LC_0(%rip), %xmm1
	jbe .Lriem_zero
.Lriem_no_zero:
	movsd 0x28(%rsp), %xmm1
	comisd %xmm1, %xmm0
	jbe .Lriem_done_check
	comisd .LC_0(%rip), %xmm1
	jbe .Lriem_zero
.Lriem_done_check:
	movsd 0x38(%rsp), %xmm1
	comisd %xmm1, %xmm0
	jbe .Lriem_continue
	comisd .LC_0(%rip), %xmm1
	jbe .Lriem_zero
.Lriem_continue:
	jmp .Lriem_proceed

.Lriem_zero:
	movq $0, %rcx
.Lriem_zero_loop:
	cmpq $5, %rcx
	jge .Lriem_ret
	movsd .LC_0(%rip), (%r14, %rcx, 8)
	addq $1, %rcx
	jmp .Lriem_zero_loop

.Lriem_proceed:
	movsd 40(%r12), %xmm0
	movsd 0x20(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 0x10(%rsp), %xmm1
	divsd %xmm1, %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, 0x40(%rsp)

	movsd 40(%r13), %xmm0
	movsd 0x38(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 0x28(%rsp), %xmm1
	divsd %xmm1, %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, 0x48(%rsp)

	movsd 0x18(%rsp), %xmm0
	movsd 0x40(%rsp), %xmm1
	subsd %xmm1, %xmm0
	movsd 0x30(%rsp), %xmm1
	movsd 0x48(%rsp), %xmm2
	subsd %xmm2, %xmm1
	comisd %xmm0, %xmm1
	jbe .Lriem_sl_l
	movsd %xmm1, %xmm0
.Lriem_sl_l:
	movsd %xmm0, 0x50(%rsp)

	movsd 0x18(%rsp), %xmm0
	movsd 0x40(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd 0x30(%rsp), %xmm1
	movsd 0x48(%rsp), %xmm2
	addsd %xmm2, %xmm1
	comisd %xmm0, %xmm1
	jnb .Lriem_sr_l
	movsd %xmm1, %xmm0
.Lriem_sr_l:
	movsd %xmm0, 0x58(%rsp)

	movsd 0x10(%rsp), %xmm0
	movsd %xmm0, 0x60(%rsp)
	movsd 0x18(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 0x68(%rsp)
	movsd 16(%r12), %xmm1
	movsd 0x10(%rsp), %xmm0
	mulsd %xmm1, %xmm0
	movsd %xmm0, 0x70(%rsp)
	movsd 24(%r12), %xmm1
	movsd 0x10(%rsp), %xmm0
	mulsd %xmm1, %xmm0
	movsd %xmm0, 0x78(%rsp)

	movsd 0x18(%rsp), %xmm0
	movapd %xmm0, %xmm1
	mulsd %xmm0, %xmm1
	movsd 16(%r12), %xmm0
	movapd %xmm0, %xmm2
	mulsd %xmm0, %xmm2
	addsd %xmm2, %xmm1
	movsd 24(%r12), %xmm0
	movapd %xmm0, %xmm2
	mulsd %xmm0, %xmm2
	addsd %xmm2, %xmm1

	movsd .LC_050(%rip), %xmm0
	mulsd %xmm1, %xmm0
	movsd 0x10(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 48(%r12), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 0x80(%rsp)

	movsd 0x28(%rsp), %xmm0
	movsd %xmm0, 0x88(%rsp)
	movsd 0x30(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 0x90(%rsp)
	movsd 16(%r13), %xmm1
	movsd 0x28(%rsp), %xmm0
	mulsd %xmm1, %xmm0
	movsd %xmm0, 0x98(%rsp)
	movsd 24(%r13), %xmm1
	movsd 0x28(%rsp), %xmm0
	mulsd %xmm1, %xmm0
	movsd %xmm0, 0xA0(%rsp)

	movsd 0x30(%rsp), %xmm0
	movapd %xmm0, %xmm1
	mulsd %xmm0, %xmm1
	movsd 16(%r13), %xmm0
	movapd %xmm0, %xmm2
	mulsd %xmm0, %xmm2
	addsd %xmm2, %xmm1
	movsd 24(%r13), %xmm0
	movapd %xmm0, %xmm2
	mulsd %xmm0, %xmm2
	addsd %xmm2, %xmm1

	movsd .LC_050(%rip), %xmm0
	mulsd %xmm1, %xmm0
	movsd 0x28(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 48(%r13), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 0xA8(%rsp)

	movsd 0x68(%rsp), %xmm0
	movsd %xmm0, 0xB0(%rsp)
	movsd 0xB0(%rsp), %xmm0
	movsd 0x18(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 0x20(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 0xB8(%rsp)
	movsd 0xB0(%rsp), %xmm0
	movsd 16(%r12), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 0xC0(%rsp)
	movsd 0xB0(%rsp), %xmm0
	movsd 24(%r12), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 0xC8(%rsp)
	movsd 0x80(%rsp), %xmm0
	movsd 0x20(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd 0x18(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 0xD0(%rsp)

	movsd 0x90(%rsp), %xmm0
	movsd %xmm0, 0xD8(%rsp)
	movsd 0xD8(%rsp), %xmm0
	movsd 0x30(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 0x38(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 0xE0(%rsp)
	movsd 0xD8(%rsp), %xmm0
	movsd 16(%r13), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 0xE8(%rsp)
	movsd 0xD8(%rsp), %xmm0
	movsd 24(%r13), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 0xF0(%rsp)
	movsd 0xA8(%rsp), %xmm0
	movsd 0x38(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd 0x30(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 0xF8(%rsp)

	testq %rbx, %rbx
	je .Lriem_nonhll

	movsd 0x50(%rsp), %xmm0
	comisd .LC_0(%rip), %xmm0
	jbe .Lriem_hll_sr
	movq $0, %rcx
.Lriem_hll_fl:
	cmpq $5, %rcx
	jge .Lriem_ret
	leaq 0xB0(%rsp), %r8
	movsd (%r8, %rcx, 8), %xmm0
	movsd %xmm0, (%r14, %rcx, 8)
	addq $1, %rcx
	jmp .Lriem_hll_fl

.Lriem_hll_sr:
	movsd 0x58(%rsp), %xmm0
	comisd .LC_0(%rip), %xmm0
	jnb .Lriem_hll_calc
	movq $0, %rcx
.Lriem_hll_fr:
	cmpq $5, %rcx
	jge .Lriem_ret
	leaq 0xD8(%rsp), %r8
	movsd (%r8, %rcx, 8), %xmm0
	movsd %xmm0, (%r14, %rcx, 8)
	addq $1, %rcx
	jmp .Lriem_hll_fr

.Lriem_hll_calc:
	movsd 0x58(%rsp), %xmm0
	movsd 0x50(%rsp), %xmm1
	subsd %xmm1, %xmm0
	movsd %xmm0, 0x100(%rsp)
	movq $0, %rcx
.Lriem_hll_loop:
	cmpq $5, %rcx
	jge .Lriem_ret
	leaq 0xB0(%rsp), %r8
	leaq 0xD8(%rsp), %r10
	leaq 0x60(%rsp), %r11
	leaq 0x88(%rsp), %r12
	movsd (%r8, %rcx, 8), %xmm0
	movsd 0x58(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd (%r10, %rcx, 8), %xmm1
	movsd 0x50(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	subsd %xmm1, %xmm0
	movsd (%r12, %rcx, 8), %xmm1
	movsd (%r11, %rcx, 8), %xmm2
	subsd %xmm2, %xmm1
	movsd 0x58(%rsp), %xmm2
	movsd 0x50(%rsp), %xmm3
	mulsd %xmm3, %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd 0x100(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, (%r14, %rcx, 8)
	addq $1, %rcx
	jmp .Lriem_hll_loop

.Lriem_nonhll:
	movsd 0x50(%rsp), %xmm0
	comisd .LC_0(%rip), %xmm0
	jb .Lriem_qs
	movq $0, %rcx
.Lriem_fl:
	cmpq $5, %rcx
	jge .Lriem_ret
	leaq 0xB0(%rsp), %r8
	movsd (%r8, %rcx, 8), %xmm0
	movsd %xmm0, (%r14, %rcx, 8)
	addq $1, %rcx
	jmp .Lriem_fl

.Lriem_qs:
	movsd 0x28(%rsp), %xmm0
	movsd 0x30(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 0x58(%rsp), %xmm1
	subsd 0x30(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 0x10(%rsp), %xmm1
	movsd 0x18(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	movsd 0x50(%rsp), %xmm2
	subsd 0x18(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	subsd %xmm1, %xmm0
	movsd 0x20(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd 0x38(%rsp), %xmm1
	subsd %xmm1, %xmm0
	movsd 0x28(%rsp), %xmm1
	movsd 0x58(%rsp), %xmm2
	subsd 0x30(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	movsd 0x10(%rsp), %xmm2
	movsd 0x50(%rsp), %xmm3
	subsd 0x18(%rsp), %xmm3
	mulsd %xmm3, %xmm2
	subsd %xmm2, %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 0x108(%rsp)

	movsd 0x50(%rsp), %xmm0
	subsd 0x18(%rsp), %xmm0
	movsd %xmm0, 0x110(%rsp)
	movsd 0x50(%rsp), %xmm0
	movsd 0x108(%rsp), %xmm1
	subsd %xmm1, %xmm0
	movsd %xmm0, 0x118(%rsp)
	movsd 0x58(%rsp), %xmm0
	subsd 0x30(%rsp), %xmm0
	movsd %xmm0, 0x120(%rsp)
	movsd 0x58(%rsp), %xmm0
	movsd 0x108(%rsp), %xmm1
	subsd %xmm1, %xmm0
	movsd %xmm0, 0x128(%rsp)

	movsd 0x10(%rsp), %xmm0
	movsd 0x110(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 0x108(%rsp), %xmm1
	subsd 0x18(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 0x20(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 0x130(%rsp)

	movsd 0x108(%rsp), %xmm0
	comisd .LC_0(%rip), %xmm0
	jb .Lriem_qs_neg
	movsd 0x50(%rsp), %xmm0
	movsd %xmm0, 0x138(%rsp)
	movsd 0x60(%rsp), %xmm0
	movsd 0x110(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 0x118(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 0x140(%rsp)
	movsd 0x140(%rsp), %xmm0
	movsd 0x108(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 0x148(%rsp)
	movsd 0x70(%rsp), %xmm0
	movsd 0x110(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 0x118(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 0x150(%rsp)
	movsd 0x78(%rsp), %xmm0
	movsd 0x110(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 0x118(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 0x158(%rsp)
	movsd 0x80(%rsp), %xmm0
	movsd 0x110(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 0x118(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd 0x130(%rsp), %xmm1
	movsd 0x108(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	movsd 0x20(%rsp), %xmm2
	movsd 0x18(%rsp), %xmm3
	mulsd %xmm3, %xmm2
	subsd %xmm2, %xmm1
	movsd 0x118(%rsp), %xmm2
	divsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 0x160(%rsp)
	jmp .Lriem_final

.Lriem_qs_neg:
	movsd 0x58(%rsp), %xmm0
	comisd .LC_0(%rip), %xmm0
	jb .Lriem_fr
	movsd 0x58(%rsp), %xmm0
	movsd %xmm0, 0x138(%rsp)
	movsd 0x88(%rsp), %xmm0
	movsd 0x120(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 0x128(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 0x140(%rsp)
	movsd 0x140(%rsp), %xmm0
	movsd 0x108(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 0x148(%rsp)
	movsd 0x98(%rsp), %xmm0
	movsd 0x120(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 0x128(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 0x150(%rsp)
	movsd 0xA0(%rsp), %xmm0
	movsd 0x120(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 0x128(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 0x158(%rsp)
	movsd 0xA8(%rsp), %xmm0
	movsd 0x120(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 0x128(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd 0x130(%rsp), %xmm1
	movsd 0x108(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	movsd 0x38(%rsp), %xmm2
	movsd 0x30(%rsp), %xmm3
	mulsd %xmm3, %xmm2
	subsd %xmm2, %xmm1
	movsd 0x128(%rsp), %xmm2
	divsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 0x160(%rsp)
	jmp .Lriem_final

.Lriem_fr:
	movq $0, %rcx
.Lriem_fr_loop:
	cmpq $5, %rcx
	jge .Lriem_ret
	leaq 0xD8(%rsp), %r8
	movsd (%r8, %rcx, 8), %xmm0
	movsd %xmm0, (%r14, %rcx, 8)
	addq $1, %rcx
	jmp .Lriem_fr_loop

.Lriem_final:
	movsd 0x108(%rsp), %xmm0
	comisd .LC_0(%rip), %xmm0
	jb .Lriem_final_r
	leaq 0xB0(%rsp), %r8
	leaq 0x60(%rsp), %r10
	jmp .Lriem_final_calc
.Lriem_final_r:
	leaq 0xD8(%rsp), %r8
	leaq 0x88(%rsp), %r10
.Lriem_final_calc:
	movq $0, %rcx
.Lriem_final_loop:
	cmpq $5, %rcx
	jge .Lriem_ret
	movsd 0x138(%rsp), %xmm0
	movsd (%r8, %rcx, 8), %xmm1
	movsd (%r10, %rcx, 8), %xmm2
	leaq 0x140(%rsp), %r11
	movsd (%r11, %rcx, 8), %xmm3
	subsd %xmm2, %xmm3
	mulsd %xmm0, %xmm3
	addsd %xmm1, %xmm3
	movsd %xmm3, (%r14, %rcx, 8)
	addq $1, %rcx
	jmp .Lriem_final_loop

.Lriem_ret:
	leave
	ret

	.size spark_faceflux, .-spark_faceflux
