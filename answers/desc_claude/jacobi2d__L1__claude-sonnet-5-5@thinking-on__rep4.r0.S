	.text
	.globl jacobi2d
	.type jacobi2d, @function

.macro SWEEP src, dst
	mov	$1, %r8
1:
	mov	%r8, %r11
	imul	%rsi, %r11
	lea	(\src,%r11,8), %r10      # placeholder, fixed below
	lea	(\dst,%r11,8), %r10      # dst row pointer
	lea	(\src,%r11,8), %r11      # src row pointer
	mov	$1, %r9
2:
	lea	4(%r9), %r12
	cmp	%rbx, %r12
	jg	3f
	lea	(%r11,%r9,8), %r12
	vmovupd	(%r12), %ymm0
	vaddpd	-8(%r12), %ymm0, %ymm0
	vaddpd	8(%r12), %ymm0, %ymm0
	vaddpd	(%r12,%rax), %ymm0, %ymm0
	vaddpd	(%r12,%r13), %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10,%r9,8)
	add	$4, %r9
	jmp	2b
3:
	cmp	%rbx, %r9
	jge	4f
	lea	(%r11,%r9,8), %r12
	vmovsd	(%r12), %xmm0
	vaddsd	-8(%r12), %xmm0, %xmm0
	vaddsd	8(%r12), %xmm0, %xmm0
	vaddsd	(%r12,%rax), %xmm0, %xmm0
	vaddsd	(%r12,%r13), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10,%r9,8)
	inc	%r9
	jmp	3b
4:
	inc	%r8
	cmp	%rbx, %r8
	jl	1b
.endm

jacobi2d:
	push	%rbx
	push	%r12
	push	%r13
	vbroadcastsd .LC02(%rip), %ymm15
	mov	%rsi, %rax
	shl	$3, %rax                 # stride in bytes
	mov	%rax, %r13
	neg	%r13                     # -stride
	lea	-1(%rsi), %rbx           # n-1
.Lt:
	test	%rdi, %rdi
	jle	.Ldone
	SWEEP	%rdx, %rcx               # B from A
	SWEEP	%rcx, %rdx               # A from B
	dec	%rdi
	jmp	.Lt
.Ldone:
	vzeroupper
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size jacobi2d, .-jacobi2d

	.section .rodata
	.align 8
.LC02:
	.double 0.2
	.section .note.GNU-stack,"",@progbits
