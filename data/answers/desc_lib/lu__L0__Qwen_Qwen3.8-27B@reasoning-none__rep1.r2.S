	.text
	.globl lu
	.type lu, @function

	.data
	.align 8
__fabs_mask:
	.quad 0x7FFFFFFFFFFFFFFF
	.quad 0x7FFFFFFFFFFFFFFF

	.text

lu:
	pushq   %rbp
	movq    %rsp, %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r11
	subq    $16, %rsp           # space to save xmm15 (16 bytes)
	movapd  %xmm15, (%rsp)     # save xmm15

	movq    %rdi, %r12          # r12 = n
	movq    %rsi, %r13          # r13 = A
	movq    %rdx, %r14          # r14 = ipiv
	xorl    %eax, %eax          # info = 0

	movapd  __fabs_mask(%rip), %xmm15   # load fabs mask

	xorl    %ecx, %ecx          # k = 0

L_outer:
	cmpq    %r12, %rcx
	jge     L_done

	movq    %rcx, %rbx          # p = k

	# |A[k*n+k]|
	movq    %r12, %rsi
	imulq   %rcx, %rsi
	addq    %rcx, %rsi
	movsd   (%r13, %rsi, 8), %xmm0
	andpd   %xmm15, %xmm0
	movapd  %xmm0, %xmm6        # |A[p*n+k]|

	movq    %rcx, %rdi
	incl    %edi                # i = k+1
L_pivot_loop:
	cmpq    %r12, %rdi
	je      L_pivot_done

	movq    %r12, %rsi
	imulq   %rdi, %rsi
	addq    %rcx, %rsi
	movsd   (%r13, %rsi, 8), %xmm1
	andpd   %xmm15, %xmm1

	comisd  %xmm6, %xmm1
	jbe     L_pivot_next

	movq    %rdi, %rbx
	movapd  %xmm1, %xmm6

L_pivot_next:
	incl    %rdi
	jmp     L_pivot_loop

L_pivot_done:
	movq    %rbx, (%r14, %rcx, 8)

	# A[p*n+k]
	movq    %r12, %rsi
	imulq   %rbx, %rsi
	addq    %rcx, %rsi
	movsd   (%r13, %rsi, 8), %xmm0

	ucomisd %xmm0, %xmm0
	jae     L_nonzero
	jne     L_check_zero        # NaN case

L_nonzero:
	cmpq    %rcx, %rbx
	je      L_do_eliminate

	xorl    %edi, %edi
L_swap_loop:
	cmpq    %r12, %rdi
	je      L_swap_done

	movq    %r12, %rsi
	imulq   %rcx, %rsi
	addq    %rdi, %rsi
	movq    %r12, %r11
	imulq   %rbx, %r11
	addq    %rdi, %r11

	movsd   (%r13, %rsi, 8), %xmm0
	movsd   (%r13, %r11, 8), %xmm1
	movsd   %xmm0, (%r13, %r11, 8)
	movsd   %xmm1, (%r13, %rsi, 8)

	incl    %rdi
	jmp     L_swap_loop

L_swap_done:

L_do_eliminate:
	movq    %r12, %rsi
	imulq   %rcx, %rsi
	addq    %rcx, %rsi
	movsd   (%r13, %rsi, 8), %xmm0

	movq    %rcx, %rdi
	incl    %edi
L_div_loop:
	cmpq    %r12, %rdi
	je      L_div_done

	movq    %r12, %rsi
	imulq   %rdi, %rsi
	addq    %rcx, %rsi
	movsd   (%r13, %rsi, 8), %xmm1
	divsd   %xmm0, %xmm1
	movsd   %xmm1, (%r13, %rsi, 8)

	incl    %rdi
	jmp     L_div_loop

L_div_done:
	jmp     L_update_trailing

L_check_zero:
	cmpl    $0, %eax
	jne     L_update_trailing
	leaq    1(%rcx), %r11
	movq    %r11, %rax

L_update_trailing:
	movq    %rcx, %rdi
	incl    %edi
L_update_i_loop:
	cmpq    %r12, %rdi
	je      L_outer_increment

	movq    %r12, %rsi
	imulq   %rdi, %rsi
	addq    %rcx, %rsi
	movsd   (%r13, %rsi, 8), %xmm2

	movq    %rcx, %r11
	incl    %r11
L_update_j_loop:
	cmpq    %r12, %r11
	je      L_update_i_next

	movq    %r12, %rsi
	imulq   %rcx, %rsi
	addq    %r11, %rsi
	movsd   (%r13, %rsi, 8), %xmm3

	movapd  %xmm2, %xmm4
	mulsd   %xmm3, %xmm4

	movq    %r12, %rsi
	imulq   %rdi, %rsi
	addq    %r11, %rsi
	movsd   (%r13, %rsi, 8), %xmm5
	subsd   %xmm4, %xmm5
	movsd   %xmm5, (%r13, %rsi, 8)

	incl    %r11
	jmp     L_update_j_loop

L_update_i_next:
	incl    %rdi
	jmp     L_update_i_loop

L_outer_increment:
	incl    %rcx
	jmp     L_outer

L_done:
	movapd  (%rsp), %xmm15     # restore xmm15
	addq    $16, %rsp
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %r11
	popq    %rbp
	ret

	.size lu, .-lu
