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
	je .Lfft_n1

.Lfft_n1:
	# Copy x[0] to y[0]
	movlpd 0(%r14), %xmm0
	movlpd 8(%r14), %xmm1
	movlpd %xmm0, 0(%r15)
	movlpd %xmm1, 8(%r15)
	leave
	ret

.Lfft_bitrev:
	# Compute bits: log2(n)
	movq %r12, %rax
	bsrq %rax, %rax
	movq %rax, %rbx     # rbx = bits

	movq $0, %r8        # i = 0
.Lfft_br_loop:
	cmpq %r12, %r8
	jge .Lfft_br_done

	# Compute bit-reversal of i (rbx bits)
	movq $0, %rcx       # r = 0
	movq $0, %rdx       # b = 0
.Lfft_br_inner:
	cmpq %rbx, %rdx
	jge .Lfft_br_inner_done
	# bit = (i >> b) & 1
	movq %r8, %rax
	shrq %rdx, %rax
	andq $1, %rax
	# shift = bits - 1 - b
	movq %rbx, %rsi
	decq %rsi
	subq %rdx, %rsi
	shlq %rsi, %rax
	orq %rax, %rcx
	incq %rdx
	jmp .Lfft_br_inner
.Lfft_br_inner_done:

	# src index = 2*i, dst index = 2*r
	movq %r8, %rax
	salq $1, %rax
	movq %rcx, %rdx
	salq $1, %rdx

	movlpd (0*(%r14,%rax,8)), %xmm0
	movlpd (0*(%r14,%rax,8)+8), %xmm1
	movlpd %xmm0, (0*(%r15,%rdx,8))
	movlpd %xmm1, (0*(%r15,%rdx,8)+8)

	incq %r8
	jmp .Lfft_br_loop
.Lfft_br_done:

	# Butterfly stages
	movq $2, %r8        # len = 2
.Lfft_stage_loop:
	cmpq %r12, %r8
	jg .Lfft_ret

	# half = len / 2
	movq %r8, %rax
	shrq $1, %rax
	movq %rax, %r9      # r9 = half

	# step = n / len
	movq %r12, %rax
	movq %r8, %rdx
	divq %rdx
	movq %rax, %r10     # r10 = step

	movq $0, %r11       # s = 0
.Lfft_s_loop:
	cmpq %r12, %r11
	jge .Lfft_s_done

	movq $0, %r14       # j = 0
.Lfft_j_loop:
	cmpq %r9, %r14
	jge .Lfft_j_done

	# tw index = 2 * j * step
	movq %r14, %rax
	imulq %r10, %rax
	salq $1, %rax

	# wr, wi
	movlpd (0*(%r13,%rax,8)), %xmm0
	movlpd (0*(%r13,%rax,8)+8), %xmm1

	# a index = s + j, b index = s + j + half
	movq %r11, %rax
	addq %r14, %rax
	salq $1, %rax
	movq %rax, %rcx     # rcx = 2*(s+j), index into y (in doubles)

	movq %rcx, %rdx
	addq %r9, %rdx
	salq $1, %rdx       # rdx = 2*(s+j+half)

	# Load a and b
	movlpd (0*(%r15,%rcx,8)), %xmm2   # a_re
	movlpd (0*(%r15,%rcx,8)+8), %xmm3   # a_im
	movlpd (0*(%r15,%rdx,8)), %xmm4   # b_re
	movlpd (0*(%r15,%rdx,8)+8), %xmm5   # b_im

	# tr = wr * b_re - wi * b_im
	# ti = wr * b_im + wi * b_re
	movlpd %xmm4, %xmm6
	mulsd %xmm0, %xmm6       # xmm6 = wr * b_re
	movlpd %xmm5, %xmm7
	mulsd %xmm1, %xmm7       # xmm7 = wi * b_im
	subsd %xmm7, %xmm6       # xmm6 = tr

	movlpd %xmm5, %xmm7
	mulsd %xmm0, %xmm7       # xmm7 = wr * b_im
	movlpd %xmm4, %xmm8
	mulsd %xmm1, %xmm8       # xmm8 = wi * b_re
	addsd %xmm8, %xmm7       # xmm7 = ti

	# b = a - (tr, ti)
	movlpd %xmm2, %xmm8
	subsd %xmm6, %xmm8       # xmm8 = a_re - tr
	movlpd %xmm8, (0*(%r15,%rdx,8))

	movlpd %xmm3, %xmm9
	subsd %xmm7, %xmm9       # xmm9 = a_im - ti
	movlpd %xmm9, (0*(%r15,%rdx,8)+8)

	# a = a + (tr, ti)
	addsd %xmm6, %xmm2       # xmm2 = a_re + tr
	movlpd %xmm2, (0*(%r15,%rcx,8))

	addsd %xmm7, %xmm3       # xmm3 = a_im + ti
	movlpd %xmm3, (0*(%r15,%rcx,8)+8)

	incq %r14
	jmp .Lfft_j_loop
.Lfft_j_done:

	addq %r8, %r11
	jmp .Lfft_s_loop
.Lfft_s_done:

	salq $1, %r8
	jmp .Lfft_stage_loop

.Lfft_ret:
	leave
	ret

	.size fft, .-fft
