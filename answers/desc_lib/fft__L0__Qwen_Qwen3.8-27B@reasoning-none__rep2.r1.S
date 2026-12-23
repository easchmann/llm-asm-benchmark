	.text
	.globl fft
	.type fft, @function

fft:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	pushq %r8
	pushq %r9
	pushq %r10
	pushq %r11
	movq %rsp, %rbp

	movq %rdi, %r12     # n
	movq %rsi, %r13     # tw
	movq %rdx, %r14     # x
	movq %rcx, %r15     # y

	cmpq $1, %r12
	jne .Lbitrev_start

	movlpd (%r14), %xmm0
	movlpd 8(%r14), %xmm1
	movlpd %xmm0, (%r15)
	movlpd %xmm1, 8(%r15)
	jmp .Lret

.Lbitrev_start:
	movq %r12, %rax
	bsrq %rax, %rax
	incq %rax
	movq %rax, %rbx     # rbx = bits

	movq $0, %r8        # i
.Lbr_loop:
	cmpq %r12, %r8
	jge .Lbr_done

	movq %r8, %rax
	movq $0, %rcx
	movq $0, %rdx
.Lbr_inner:
	cmpq %rbx, %rdx
	jge .Lbr_inner_done
	movq %r8, %rax
	shrq %rdx, %rax
	andq $1, %rax
	movq %rbx, %rsi
	subq %rdx, %rsi
	decq %rsi
	shlq %rsi, %rax
	orq %rax, %rcx
	incq %rdx
	jmp .Lbr_inner
.Lbr_inner_done:

	movq %r8, %rax
	shlq $1, %rax
	movq %rcx, %rdx
	shlq $1, %rdx
	movlpd 0(%r14,%rax,8), %xmm0
	movlpd 8(%r14,%rax,8), %xmm1
	movlpd %xmm0, 0(%r15,%rdx,8)
	movlpd %xmm1, 8(%r15,%rdx,8)
	incq %r8
	jmp .Lbr_loop
.Lbr_done:

	movq $2, %r8
.Lstage_loop:
	cmpq %r12, %r8
	jg .Lret

	movq %r8, %rax
	shrq $1, %rax
	movq %rax, %r9

	movq %r12, %rax
	movq %r8, %rdx
	divq %rdx
	movq %rax, %r10

	movq $0, %r11
.Ls_loop:
	cmpq %r12, %r11
	jge .Ls_done

	movq $0, %r14
.Lj_loop:
	cmpq %r9, %r14
	jge .Lj_done

	movq %r14, %rax
	imulq %r10, %rax
	shlq $1, %rax
	movlpd 0(%r13,%rax,8), %xmm0
	movlpd 8(%r13,%rax,8), %xmm1

	movq %r11, %rax
	addq %r14, %rax
	shlq $1, %rax
	movq %rax, %rcx

	movq %rax, %rdx
	movq %r9, %rax
	shlq $1, %rax
	addq %rax, %rdx

	movlpd 0(%r15,%rcx,8), %xmm2
	movlpd 8(%r15,%rcx,8), %xmm3
	movlpd 0(%r15,%rdx,8), %xmm4
	movlpd 8(%r15,%rdx,8), %xmm5

	# tr = wr*b_re - wi*b_im, ti = wr*b_im + wi*b_re
	mulsd %xmm4, %xmm6
	movlpd %xmm0, %xmm7
	mulsd %xmm4, %xmm7
	movlpd %xmm7, %xmm6  # This is getting complicated with scalar ops.

	# Let me use a cleaner scalar approach:
	# wr = xmm0, wi = xmm1, b_re = xmm4, b_im = xmm5
	# tr = wr*b_re - wi*b_im
	# ti = wr*b_im + wi*b_re

	movlpd %xmm4, %xmm6    # xmm6 = b_re
	mulsd %xmm0, %xmm6     # xmm6 = wr * b_re
	movlpd %xmm5, %xmm7    # xmm7 = b_im
	mulsd %xmm1, %xmm7     # xmm7 = wi * b_im
	subsd %xmm7, %xmm6     # xmm6 = tr

	movlpd %xmm5, %xmm7    # xmm7 = b_im
	mulsd %xmm0, %xmm7     # xmm7 = wr * b_im
	movlpd %xmm4, %xmm0    # Hmm, I need wi*b_re
	movlpd %xmm1, %xmm4    # But xmm1 was wi... wait, I overwrote xmm0? No, xmm0 is still wr.
	# Let me reload wi:
	# Actually xmm1 = wi still
	movlpd %xmm4, %xmm8    # xmm8 = b_re
	mulsd %xmm1, %xmm8     # xmm8 = wi * b_re
	addsd %xmm8, %xmm7     # xmm7 = ti

	# Now xmm6 = tr, xmm7 = ti
	# b[0] = a[0] - tr, b[1] = a[1] - ti
	# a[0] = a[0] + tr, a[1] = a[1] + ti

	movlpd %xmm2, %xmm8    # xmm8 = a_re
	movlpd %xmm3, %xmm9    # xmm9 = a_im

	subsd %xmm6, %xmm8     # xmm8 = a_re - tr
	movlpd %xmm8, 0(%r15,%rdx,8)

	subsd %xmm7, %xmm9     # xmm9 = a_im - ti
	movlpd %xmm9, 8(%r15,%rdx,8)

	addsd %xmm6, %xmm2     # xmm2 = a_re + tr
	movlpd %xmm2, 0(%r15,%rcx,8)

	addsd %xmm7, %xmm3     # xmm3 = a_im + ti
	movlpd %xmm3, 8(%r15,%rcx,8)

	incq %r14
	jmp .Lj_loop
.Lj_done:

	addq %r8, %r11
	jmp .Ls_loop
.Ls_done:

	salq $1, %r8
	jmp .Lstage_loop

.Lret:
	leave
	ret

	.size fft, .-fft
