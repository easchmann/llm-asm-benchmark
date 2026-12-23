	.text
	.globl lu
	.type lu, @function

	.section .rodata
	.align 8
.L_abs_mask:
	.dq 0x7FFFFFFFFFFFFFFF
.L_zero_dbl:
	.dq 0x0

	.section .text

lu:
	push rbp
	push rbx
	push r12
	push r13
	push r14
	push r15
	push rdi
	push rsi
	push rdx
	push rcx
	push r8
	push r9
	push r10
	push r11
	mov rbp, rsp

	mov r12, rdi      # n
	mov r13, rsi      # A
	mov r14, rdx      # ipiv
	mov r15, 0        # k

.lu_col_loop:
	cmp r15, r12
	jge .lu_done

	mov rax, r15
	movapd xmm0, .L_zero_dbl
	mov rbx, r15

.lu_find_pivot:
	cmp rax, r12
	jge .lu_pivot_found
	mov rcx, rax
	imul rcx, r12
	add rcx, r15
	movsd xmm1, [r13 + rcx*8]
	movapd xmm2, xmm1
	andpd xmm2, .L_abs_mask
	ucomisd xmm0, xmm2
	ja .lu_fp_keep
	movapd xmm0, xmm2
	mov rbx, rax
.lu_fp_keep:
	inc rax
	jmp .lu_find_pivot

.lu_pivot_found:
	ucomisd xmm0, .L_zero_dbl
	je .lu_singular
	jp .lu_singular

	cmp rbx, r15
	je .lu_no_swap
	mov rcx, r15
	imul rcx, r12
	lea r8, [r13 + rcx*8]
	mov rcx, rbx
	imul rcx, r12
	lea r9, [r13 + rcx*8]
	mov r10, r12
	xor rcx, rcx
.lu_swap_loop:
	movapd xmm1, [r8 + rcx*8]
	movapd xmm2, [r9 + rcx*8]
	movapd [r8 + rcx*8], xmm2
	movapd [r9 + rcx*8], xmm1
	inc rcx
	dec r10
	jnz .lu_swap_loop

.lu_no_swap:
	mov [r14 + r15*8], rbx

	mov rcx, r15
	imul rcx, r12
	add rcx, r15
	movsd xmm4, [r13 + rcx*8]

	mov rax, r15
	inc rax

.lu_elim_row:
	cmp rax, r12
	jge .lu_next_col
	mov rcx, rax
	imul rcx, r12
	lea r10, [r13 + rcx*8]
	lea rcx, [r10 + r15*8]
	movsd xmm5, [rcx]
	divsd xmm5, xmm4
	movsd [rcx], xmm5
	mov r11, r15
	inc r11

.lu_elim_col:
	cmp r11, r12
	jge .lu_next_row_i
	lea r8, [r10 + r11*8]
	movapd xmm6, [r8]
	mov rcx, r15
	imul rcx, r12
	add rcx, r11
	movapd xmm7, [r13 + rcx*8]
	mulsd xmm7, xmm5
	subsd xmm6, xmm7
	movapd [r8], xmm6
	inc r11
	jmp .lu_elim_col

.lu_next_row_i:
	inc rax
	jmp .lu_elim_row

.lu_next_col:
	inc r15
	jmp .lu_col_loop

.lu_singular:
	mov [r14 + r15*8], rbx
	inc r15
	mov rax, r15
	jmp .lu_epilogue

.lu_done:
	xor rax, rax

.lu_epilogue:
	pop r11
	pop r10
	pop r9
	pop r8
	pop rcx
	pop rdx
	pop rsi
	pop rdi
	pop r15
	pop r14
	pop r13
	pop r12
	pop rbx
	pop rbp
	ret

	.size lu, .-lu
