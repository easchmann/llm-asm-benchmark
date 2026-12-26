	.section .rodata
	.p2align 3
.LC3_avg3:
	.double 3.0

	.macro SWEEP3 src, dst
	movl $1, %eax
.Lvec_\@:
	movq %r8, %r10
	subq %rax, %r10
	cmpq $3, %r10
	jl .Ltail_\@
	vmovupd -8(\src,%rax,8), %ymm0
	vmovupd 0(\src,%rax,8), %ymm1
	vmovupd 8(\src,%rax,8), %ymm2
	vaddpd %ymm1, %ymm0, %ymm0
	vaddpd %ymm2, %ymm0, %ymm0
	vdivpd %ymm4, %ymm0, %ymm0
	vmovupd %ymm0, 0(\dst,%rax,8)
	addq $4, %rax
	jmp .Lvec_\@
.Ltail_\@:
	cmpq %r8, %rax
	jg .Ldone_\@
	vmovsd -8(\src,%rax,8), %xmm0
	vmovsd 0(\src,%rax,8), %xmm1
	vmovsd 8(\src,%rax,8), %xmm2
	vaddsd %xmm1, %xmm0, %xmm0
	vaddsd %xmm2, %xmm0, %xmm0
	vdivsd %xmm4, %xmm0, %xmm0
	vmovsd %xmm0, 0(\dst,%rax,8)
	incq %rax
	jmp .Ltail_\@
.Ldone_\@:
	.endm

	.text
	.globl avg3_sweeps
	.type avg3_sweeps,@function
avg3_sweeps:
	testq %rsi, %rsi
	jle .Lret_early
	leaq -2(%rcx), %r8
	vbroadcastsd .LC3_avg3(%rip), %ymm4
.Lrep_loop:
	SWEEP3 %rdx, %rdi
	SWEEP3 %rdi, %rdx
	decq %rsi
	jne .Lrep_loop
	vzeroupper
	ret
.Lret_early:
	ret
	.size avg3_sweeps, .-avg3_sweeps

	.section .note.GNU-stack,"",@progbits
