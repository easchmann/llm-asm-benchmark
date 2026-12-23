	.text
	.globl jacobi2d
	.type jacobi2d, @function

# one Jacobi sweep: \S = source base reg, \D = destination base reg
# r8 = n-1, r11 = n*8, r13 = -n*8, rbx = n-4 (vector limit)
.macro SWEEP S, D
	lea	(\S,%r11), %rax
	lea	(\D,%r11), %r10
	mov	$1, %r9
.Lrow\@:
	mov	$1, %rsi
.Lvec\@:
	cmp	%rbx, %rsi
	jge	.Ltail\@
	lea	(%rax,%rsi,8), %r12
	vmovupd	(%r12), %ymm0
	vaddpd	-8(%r12), %ymm0, %ymm0
	vaddpd	8(%r12), %ymm0, %ymm0
	vaddpd	(%r12,%r11), %ymm0, %ymm0
	vaddpd	(%r12,%r13), %ymm0, %ymm0
	vmulpd	%ymm15, %ymm0, %ymm0
	vmovupd	%ymm0, (%r10,%rsi,8)
	add	$4, %rsi
	jmp	.Lvec\@
.Ltail\@:
	cmp	%r8, %rsi
	jge	.Lrowend\@
	lea	(%rax,%rsi,8), %r12
	vmovsd	(%r12), %xmm0
	vaddsd	-8(%r12), %xmm0, %xmm0
	vaddsd	8(%r12), %xmm0, %xmm0
	vaddsd	(%r12,%r11), %xmm0, %xmm0
	vaddsd	(%r12,%r13), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r10,%rsi,8)
	inc	%rsi
	jmp	.Ltail\@
.Lrowend\@:
	add	%r11, %rax
	add	%r11, %r10
	inc	%r9
	cmp	%r8, %r9
	jl	.Lrow\@
.endm

jacobi2d:
	push	%rbx
	push	%r12
	push	%r13
	lea	-1(%rsi), %r8
	lea	-4(%rsi), %rbx
	mov	%rsi, %r11
	shl	$3, %r11
	mov	%r11, %r13
	neg	%r13
	vbroadcastsd .LC02(%rip), %ymm15
.Lstep:
	SWEEP %rdx, %rcx
	SWEEP %rcx, %rdx
	dec	%rdi
	jnz	.Lstep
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
