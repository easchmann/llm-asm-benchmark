.globl spark_shockdetect
.text
spark_shockdetect:
	push %rbp
	mov %rsp, %rbp
	
	cmp $0, %rdi
	jle .L_done
	
	xor %r8, %r8
	
	movsd .L_dbl_max(%rip), %xmm6
	
.L_loop_i:
	cmp %rdi, %r8
	jge .L_done
	
	mov %r8, %r9
	imul $56, %r9
	
	movsd %xmm6, %xmm1
	movsd %xmm6, %xmm2
	
	mov $-1, %r10
	
.L_loop_ii:
	cmp $2, %r10
	jg .L_end_loop_ii
	
	mov %r10, %r11
	add $1, %r11
	imul $56, %r11
	
	minsd 32(%rsi, %r11), %xmm1
	
	movsd 0(%rsi, %r11), %xmm3
	maxsd %xmm0, %xmm3
	movsd 40(%rsi, %r11), %xmm4
	movsd 32(%rsi, %r11), %xmm5
	mulsd %xmm5, %xmm4
	divsd %xmm3, %xmm4
	sqrtsd %xmm4, %xmm4
	minsd %xmm4, %xmm2
	
	inc %r10
	jmp .L_loop_ii
	
.L_end_loop_ii:
	
	movsd 8(%rsi, %r9), %xmm3
	movsd 120(%rsi, %r9), %xmm4
	subsd %xmm3, %xmm4
	movsd .L_half(%rip), %xmm8
	mulsd %xmm8, %xmm4
	
	movsd 32(%rsi, %r9), %xmm3
	movsd 144(%rsi, %r9), %xmm5
	subsd %xmm3, %xmm5
	
	movq %xmm5, %rax
	mov $0x7FFFFFFFFFFFFFFF, %r10
	and %r10, %rax
	movq %rax, %xmm5
	
	mulsd %xmm8, %xmm5
	
	movsd %xmm1, %xmm3
	mulsd %xmm8, %xmm3
	comisd %xmm3, %xmm5
	jb .L_shock_zero
	
	movsd %xmm2, %xmm3
	movsd .L_neg_tenth(%rip), %xmm9
	mulsd %xmm9, %xmm3
	comisd %xmm3, %xmm4
	ja .L_shock_zero
	
	mov $1, %rax
	mov %rax, (%rdx, %r8, 8)
	jmp .L_next_i
	
.L_shock_zero:
	xor %rax, %rax
	mov %rax, (%rdx, %r8, 8)
	
.L_next_i:
	inc %r8
	jmp .L_loop_i
	
.L_done:
	pop %rbp
	ret

.section .rodata
.L_half:
	.double 0.5
.L_neg_tenth:
	.double -0.1
.L_dbl_max:
	.double 1.7976931348623157e+308
