.globl spark_shockdetect
.text
spark_shockdetect:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	
	cmp $0, %rdi
	jle .L_done
	
	xor %r8, %r8
	
.L_loop_i:
	cmp %rdi, %r8
	jge .L_done
	
	mov %r8, %r9
	imul $56, %r9
	
	mov $-1, %r10
	movsd .L_dbl_max(%rip), %xmm1
	movsd .L_dbl_max(%rip), %xmm2
	
.L_loop_ii:
	cmp $2, %r10
	jg .L_end_loop_ii
	
	mov %r9, %r11
	mov %r10, %r12
	add $1, %r12
	imul $56, %r12
	add %r12, %r11
	
	movsd 32(%rsi, %r11, 1), %xmm3
	minsd %xmm3, %xmm1
	
	movsd (%rsi, %r11, 1), %xmm4
	maxsd %xmm0, %xmm4
	movsd 40(%rsi, %r11, 1), %xmm5
	mulsd %xmm3, %xmm5
	divsd %xmm4, %xmm5
	sqrtsd %xmm5, %xmm5
	
	minsd %xmm5, %xmm2
	
	inc %r10
	jmp .L_loop_ii
	
.L_end_loop_ii:
	
	movsd 120(%rsi, %r9, 1), %xmm3
	movsd 8(%rsi, %r9, 1), %xmm4
	subsd %xmm4, %xmm3
	movsd .L_half(%rip), %xmm8
	mulsd %xmm8, %xmm3
	
	movsd 144(%rsi, %r9, 1), %xmm4
	movsd 32(%rsi, %r9, 1), %xmm5
	subsd %xmm5, %xmm4
	
	movq %xmm4, %rax
	mov $0x7FFFFFFFFFFFFFFF, %r10
	and %r10, %rax
	movq %rax, %xmm4
	
	mulsd %xmm8, %xmm4
	
	movsd %xmm1, %xmm5
	mulsd %xmm8, %xmm5
	comisd %xmm5, %xmm4
	jb .L_shock_zero
	
	movsd %xmm2, %xmm5
	movsd .L_neg_tenth(%rip), %xmm9
	mulsd %xmm9, %xmm5
	comisd %xmm5, %xmm3
	ja .L_shock_zero
	
	mov $1, %rax
	mov %rax, (%rdx, %r8, 8)
	jmp .L_next_i
	
.L_shock_zero:
	mov $0, %rax
	mov %rax, (%rdx, %r8, 8)
	
.L_next_i:
	inc %r8
	jmp .L_loop_i
	
.L_done:
	pop %r12
	pop %rbx
	pop %rbp
	ret

.section .rodata
.L_half:
	.double 0.5
.L_neg_tenth:
	.double -0.1
.L_dbl_max:
	.double 1.7976931348623157e+308
