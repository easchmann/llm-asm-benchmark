	.text
	.globl spark_weno
	.type spark_weno, @function
	.align 16

spark_weno:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r8

	mov %rdi, -8(%rbp)
	mov %rsi, -16(%rbp)
	mov %rdx, -24(%rbp)
	movsd %xmm0, -32(%rbp)
	movsd %xmm1, -40(%rbp)
	mov %rcx, -48(%rbp)
	mov %r8, -56(%rbp)

	mov $64, %rax
	sub %rax, %rsp
	and $-32, %rsp

	mov -8(%rbp), %r13
	mov -16(%rbp), %r14
	mov -24(%rbp), %r15
	mov -48(%rbp), %r12
	mov -56(%rbp), %r8
	movsd -32(%rbp), %xmm13
	movsd -40(%rbp), %xmm14

	test %r13, %r13
	jle .Ldone

	mov $0, %ecx

.Lcell_loop:
	mov %ecx, %eax
	lea (,%rax,7), %r10
	lea 14(%r14,%r10,8), %r9

	mov $0, %esi

.Lvar_loop:
	mov %esi, %eax
	lea (,%rax,8), %r11

	movsd (%r9,%r11), %xmm0
	movsd 56(%r9,%r11), %xmm1
	movsd 112(%r9,%r11), %xmm2
	movsd 168(%r9,%r11), %xmm3
	movsd 224(%r9,%r11), %xmm4

	movsd %xmm0, 0(%rsp)
	movsd %xmm1, 8(%rsp)
	movsd %xmm2, 16(%rsp)
	movsd %xmm3, 24(%rsp)
	movsd %xmm4, 32(%rsp)

	movsd 0(%rsp), %xmm0
	movsd 8(%rsp), %xmm1
	movsd 16(%rsp), %xmm2
	movsd 24(%rsp), %xmm3
	movsd 32(%rsp), %xmm4

	movsd %xmm0, %xmm5
	movsd %xmm1, %xmm6
	mulsd $-2.0, %xmm6
	addsd %xmm6, %xmm5
	addsd %xmm2, %xmm5
	mulsd %xmm5, %xmm5
	movsd $1.0833333333333333, %xmm6
	mulsd %xmm6, %xmm5

	movsd %xmm0, %xmm6
	movsd %xmm1, %xmm7
	mulsd $-4.0, %xmm7
	addsd %xmm7, %xmm6
	movsd %xmm2, %xmm7
	mulsd $3.0, %xmm7
	addsd %xmm7, %xmm6
	mulsd %xmm6, %xmm6
	movsd $0.25, %xmm7
	mulsd %xmm7, %xmm6
	addsd %xmm6, %xmm5
	movsd %xmm5, 40(%rsp)

	movsd 8(%rsp), %xmm6
	movsd 16(%rsp), %xmm7
	mulsd $-2.0, %xmm7
	addsd %xmm7, %xmm6
	movsd 24(%rsp), %xmm7
	addsd %xmm7, %xmm6
	mulsd %xmm6, %xmm6
	movsd $1.0833333333333333, %xmm7
	mulsd %xmm7, %xmm6

	movsd 8(%rsp), %xmm7
	movsd 24(%rsp), %xmm0
	subsd %xmm0, %xmm7
	mulsd %xmm7, %xmm7
	movsd $0.25, %xmm0
	mulsd %xmm0, %xmm7
	addsd %xmm7, %xmm6
	movsd %xmm6, 48(%rsp)

	movsd 16(%rsp), %xmm7
	movsd 24(%rsp), %xmm0
	mulsd $-2.0, %xmm0
	addsd %xmm0, %xmm7
	movsd 32(%rsp), %xmm0
	addsd %xmm0, %xmm7
	mulsd %xmm7, %xmm7
	movsd $1.0833333333333333, %xmm0
	mulsd %xmm0, %xmm7

	movsd 16(%rsp), %xmm0
	mulsd $3.0, %xmm0
	movsd 24(%rsp), %xmm1
	mulsd $-4.0, %xmm1
	addsd %xmm1, %xmm0
	movsd 32(%rsp), %xmm1
	addsd %xmm1, %xmm0
	mulsd %xmm0, %xmm0
	movsd $0.25, %xmm1
	mulsd %xmm1, %xmm0
	addsd %xmm0, %xmm7
	movsd %xmm7, 56(%rsp)

	movsd 40(%rsp), %xmm0
	movsd 56(%rsp), %xmm1
	subsd %xmm1, %xmm0
	movsd %xmm0, %xmm2
	movsd $0x7FFFFFFFFFFFFFFF, %xmm3
	andpd %xmm3, %xmm2
	movsd %xmm2, 64(%rsp)

	movsd 64(%rsp), %xmm0
	movsd 40(%rsp), %xmm1
	movsd $1e-36, %xmm2
	addsd %xmm2, %xmm1
	divsd %xmm1, %xmm0
	movsd $1.0, %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 72(%rsp)

	movsd 64(%rsp), %xmm0
	movsd 48(%rsp), %xmm1
	movsd $1e-36, %xmm2
	addsd %xmm2, %xmm1
	divsd %xmm1, %xmm0
	movsd $1.0, %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 80(%rsp)

	movsd 64(%rsp), %xmm0
	movsd 56(%rsp), %xmm1
	movsd $1e-36, %xmm2
	addsd %xmm2, %xmm1
	divsd %xmm1, %xmm0
	movsd $1.0, %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 88(%rsp)

	movsd 72(%rsp), %xmm0
	movsd $0.1, %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 96(%rsp)

	movsd 80(%rsp), %xmm0
	movsd $0.6, %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 104(%rsp)

	movsd 88(%rsp), %xmm0
	movsd $0.3, %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 112(%rsp)

	movsd 96(%rsp), %xmm0
	movsd 104(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd 112(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 120(%rsp)

	movsd 96(%rsp), %xmm0
	movsd 120(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 128(%rsp)

	movsd 104(%rsp), %xmm0
	movsd 120(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 136(%rsp)

	movsd 112(%rsp), %xmm0
	movsd 120(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 144(%rsp)

	movsd 0(%rsp), %xmm0
	movsd $2.0, %xmm1
	mulsd %xmm1, %xmm0
	movsd 8(%rsp), %xmm1
	movsd $-7.0, %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd 16(%rsp), %xmm1
	movsd $11.0, %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd $6.0, %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 152(%rsp)

	movsd 8(%rsp), %xmm0
	movsd $-1.0, %xmm1
	mulsd %xmm1, %xmm0
	movsd 16(%rsp), %xmm1
	movsd $5.0, %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%rsp), %xmm1
	movsd $2.0, %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd $6.0, %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 160(%rsp)

	movsd 16(%rsp), %xmm0
	movsd $2.0, %xmm1
	mulsd %xmm1, %xmm0
	movsd 24(%rsp), %xmm1
	movsd $5.0, %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd 32(%rsp), %xmm1
	movsd $-1.0, %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd $6.0, %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 168(%rsp)

	movsd 0(%rsp), %xmm0
	movsd $-1.0, %xmm1
	mulsd %xmm1, %xmm0
	movsd 8(%rsp), %xmm1
	movsd $5.0, %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd 16(%rsp), %xmm1
	movsd $2.0, %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd $6.0, %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 176(%rsp)

	movsd 8(%rsp), %xmm0
	movsd $2.0, %xmm1
	mulsd %xmm1, %xmm0
	movsd 16(%rsp), %xmm1
	movsd $5.0, %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%rsp), %xmm1
	movsd $-1.0, %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd $6.0, %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 184(%rsp)

	movsd 16(%rsp), %xmm0
	movsd $11.0, %xmm1
	mulsd %xmm1, %xmm0
	movsd 24(%rsp), %xmm1
	movsd $-7.0, %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd 32(%rsp), %xmm1
	movsd $2.0, %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd $6.0, %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 192(%rsp)

	movsd 72(%rsp), %xmm0
	movsd $0.3, %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 200(%rsp)

	movsd 80(%rsp), %xmm0
	movsd $0.6, %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 208(%rsp)

	movsd 88(%rsp), %xmm0
	movsd $0.1, %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 216(%rsp)

	movsd 200(%rsp), %xmm0
	movsd 208(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd 216(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 224(%rsp)

	movsd 200(%rsp), %xmm0
	movsd 224(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 232(%rsp)

	movsd 208(%rsp), %xmm0
	movsd 224(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 240(%rsp)

	movsd 216(%rsp), %xmm0
	movsd 224(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 248(%rsp)

	movsd 128(%rsp), %xmm0
	movsd 152(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 136(%rsp), %xmm1
	movsd 160(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd 144(%rsp), %xmm1
	movsd 168(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 256(%rsp)

	movsd 232(%rsp), %xmm0
	movsd 176(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 240(%rsp), %xmm1
	movsd 184(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd 248(%rsp), %xmm1
	movsd 192(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 264(%rsp)

	mov %esi, %eax
	lea (,%rax,7), %r10
	lea 0(%r12,%r10,8), %r11
	movsd 256(%rsp), %xmm0
	movsd %xmm0, (%r11)
	lea 8(%r11), %r11
	movsd 256(%rsp), %xmm0
	movsd %xmm0, (%r11)
	lea 8(%r11), %r11
	movsd 256(%rsp), %xmm0
	movsd %xmm0, (%r11)
	lea 8(%r11), %r11
	movsd 256(%rsp), %xmm0
	movsd %xmm0, (%r11)
	lea 8(%r11), %r11
	movsd 256(%rsp), %xmm0
	movsd %xmm0, (%r11)
	lea 8(%r11), %r11
	movsd 256(%rsp), %xmm0
	movsd %xmm0, (%r11)
	lea 8(%r11), %r11
	movsd 256(%rsp), %xmm0
	movsd %xmm0, (%r11)

	mov %esi, %eax
	lea (,%rax,7), %r10
	lea 0(%r8,%r10,8), %r11
	movsd 264(%rsp), %xmm0
	movsd %xmm0, (%r11)
	lea 8(%r11), %r11
	movsd 264(%rsp), %xmm0
	movsd %xmm0, (%r11)
	lea 8(%r11), %r11
	movsd 264(%rsp), %xmm0
	movsd %xmm0, (%r11)
	lea 8(%r11), %r11
	movsd 264(%rsp), %xmm0
	movsd %xmm0, (%r11)
	lea 8(%r11), %r11
	movsd 264(%rsp), %xmm0
	movsd %xmm0, (%r11)
	lea 8(%r11), %r11
	movsd 264(%rsp), %xmm0
	movsd %xmm0, (%r11)
	lea 8(%r11), %r11
	movsd 264(%rsp), %xmm0
	movsd %xmm0, (%r11)

	add $1, %esi
	cmp $7, %esi
	jle .Lvar_loop

	mov %ecx, %eax
	lea (,%rax,7), %r10
	lea 0(%r12,%r10,8), %r11
	movsd (%r11), %xmm0
	comisd %xmm13, %xmm0
	jbe .Lskip_m1
	movsd %xmm0, (%r11)
	jmp .Lskip_m2
.Lskip_m1:
	movsd %xmm13, (%r11)
.Lskip_m2:
	lea 32(%r11), %r11
	movsd (%r11), %xmm0
	comisd %xmm14, %xmm0
	jbe .Lskip_m3
	movsd %xmm0, (%r11)
	jmp .Lskip_m4
.Lskip_m3:
	movsd %xmm14, (%r11)
.Lskip_m4:

	mov %ecx, %eax
	lea (,%rax,7), %r10
	lea 0(%r8,%r10,8), %r11
	movsd (%r11), %xmm0
	comisd %xmm13, %xmm0
	jbe .Lskip_p1
	movsd %xmm0, (%r11)
	jmp .Lskip_p2
.Lskip_p1:
	movsd %xmm13, (%r11)
.Lskip_p2:
	lea 32(%r11), %r11
	movsd (%r11), %xmm0
	comisd %xmm14, %xmm0
	jbe .Lskip_p3
	movsd %xmm0, (%r11)
	jmp .Lskip_p4
.Lskip_p3:
	movsd %xmm14, (%r11)
.Lskip_p4:

	inc %ecx
	cmp %r13, %ecx
	jl .Lcell_loop

.Ldone:
	add $64, %rsp
	and $-32, %rsp
	pop %r8
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
	.size spark_weno, .-spark_weno
