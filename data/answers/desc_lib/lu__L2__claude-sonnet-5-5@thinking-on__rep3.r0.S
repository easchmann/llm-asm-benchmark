	.text
	.globl lu
	.type lu, @function
lu:
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	mov %rdi, %r10
	shl $3, %r10            # row stride in bytes
	xor %r9d, %r9d          # info
	xor %r8d, %r8d          # k
	pcmpeqd %xmm7, %xmm7
	psrlq $1, %xmm7         # abs mask
.Lk:
	cmp %rdi, %r8
	jge .Ldone
	mov %r8, %r11
	imul %r10, %r11
	add %rsi, %r11          # row k
	lea (%r11,%r8,8), %rcx  # &A[k,k]
	movsd (%rcx), %xmm0
	andpd %xmm7, %xmm0
	mov %r8, %rbx           # p
	lea 1(%r8), %r13
	mov %rcx, %r12
.Ls:
	cmp %rdi, %r13
	jge .Lsdone
	add %r10, %r12
	movsd (%r12), %xmm1
	andpd %xmm7, %xmm1
	ucomisd %xmm1, %xmm0
	jae .Lskip
	movapd %xmm1, %xmm0
	mov %r13, %rbx
.Lskip:
	inc %r13
	jmp .Ls
.Lsdone:
	mov %rbx, (%rdx,%r8,8)
	xorpd %xmm1, %xmm1
	ucomisd %xmm1, %xmm0
	jne .Lnz
	test %r9, %r9
	jnz .Lnext
	lea 1(%r8), %r9
	jmp .Lnext
.Lnz:
	cmp %r8, %rbx
	je .Lnoswap
	mov %rbx, %r14
	imul %r10, %r14
	add %rsi, %r14          # row p
	mov %r11, %r12
	mov %rdi, %r13
.Lsw:
	movsd (%r12), %xmm1
	movsd (%r14), %xmm2
	movsd %xmm2, (%r12)
	movsd %xmm1, (%r14)
	add $8, %r12
	add $8, %r14
	dec %r13
	jnz .Lsw
.Lnoswap:
	movsd (%rcx), %xmm2     # pivot
	mov %rcx, %r12
	lea 1(%r8), %r13
.Lrow:
	cmp %rdi, %r13
	jge .Lnext
	add %r10, %r12
	movsd (%r12), %xmm3
	divsd %xmm2, %xmm3
	movsd %xmm3, (%r12)
	mov %rdi, %r14
	sub %r8, %r14
	dec %r14                # remaining columns
	lea 8(%r12), %rbx       # dst
	lea 8(%rcx), %rax       # src (row k)
	vbroadcastsd %xmm3, %ymm3
.Lv:
	cmp $4, %r14
	jl .Lt
	vmovupd (%rax), %ymm4
	vmulpd %ymm3, %ymm4, %ymm4
	vmovupd (%rbx), %ymm5
	vsubpd %ymm4, %ymm5, %ymm5
	vmovupd %ymm5, (%rbx)
	add $32, %rax
	add $32, %rbx
	sub $4, %r14
	jmp .Lv
.Lt:
	test %r14, %r14
	jz .Lrowend
	movsd (%rax), %xmm4
	mulsd %xmm3, %xmm4
	movsd (%rbx), %xmm5
	subsd %xmm4, %xmm5
	movsd %xmm5, (%rbx)
	add $8, %rax
	add $8, %rbx
	dec %r14
	jmp .Lt
.Lrowend:
	vzeroupper
	inc %r13
	jmp .Lrow
.Lnext:
	inc %r8
	jmp .Lk
.Ldone:
	mov %r9, %rax
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	ret
	.size lu, .-lu
	.section .note.GNU-stack,"",@progbits
