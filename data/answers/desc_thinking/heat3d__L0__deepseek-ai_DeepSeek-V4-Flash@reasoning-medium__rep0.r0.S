	.text
.globl heat3d
heat3d:
	pushq %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $8, %rsp

	# Save arguments
	movq %rdi, %rbx        # tsteps
	movq %rsi, %r12        # n
	movq %rdx, %r14        # A
	movq %rcx, %r15        # B

	# n2 = n*n
	movq %r12, %r13
	imulq %r12, %r13

	# Nint = n-2
	movq %r12, %rax
	subq $2, %rax
	movq %rax, (%rsp)

	# Load constants 2.0 and 0.125
	movsd .L2_0(%rip), %xmm14
	movsd .L0_125(%rip), %xmm15

	# t loop
.Lt_loop:
	cmpq $0, %rbx
	jle .Lend_t

	# Pass 1: B = heat(A)
	movq $1, %r8
.Lp1_i_loop:
	movq (%rsp), %rax
	cmpq %rax, %r8
	jg .Lp1_i_done
	movq $1, %r9
.Lp1_j_loop:
	movq (%rsp), %rax
	cmpq %rax, %r9
	jg .Lp1_j_done

	# Compute base pointer for A_c = A + (i*n + j)*n
	movq %r8, %rax
	imulq %r13, %rax    # i*n2
	movq %r9, %r11
	imulq %r12, %r11    # j*n
	addq %r11, %rax     # offset = i*n2 + j*n
	leaq (,%rax,8), %rax
	leaq (%r14,%rax), %rdi  # A_c
	leaq (%r15,%rax), %rbp  # B_c

	# A_ip1 = A_c + n2*8
	movq %r13, %r11
	shlq $3, %r11
	leaq (%rdi,%r11), %rsi
	# A_im1 = A_c - n2*8
	movq %rdi, %rdx
	subq %r11, %rdx
	# A_jp1 = A_c + n*8
	movq %r12, %r10
	shlq $3, %r10
	leaq (%rdi,%r10), %rcx
	# A_jm1 = A_c - n*8
	movq %rdi, %r11
	subq %r10, %r11

	# k loop
	movq $1, %r10
.Lp1_k_loop:
	movq (%rsp), %rax
	cmpq %rax, %r10
	jg .Lp1_k_done

	movsd (rdi,%r10,8), %xmm0   # a_center
	movsd (rsi,%r10,8), %xmm1   # a_ip1
	movsd (rdx,%r10,8), %xmm2   # a_im1
	movsd (rcx,%r10,8), %xmm3   # a_jp1
	movsd (r11,%r10,8), %xmm4   # a_jm1
	movsd 8(rdi,%r10,8), %xmm5  # a_kp1
	movsd -8(rdi,%r10,8), %xmm6 # a_km1

	# x0 = a_ip1 - 2*a_center + a_im1
	vmulsd %xmm0, %xmm14, %xmm7
	vsubsd %xmm7, %xmm1, %xmm7
	vaddsd %xmm2, %xmm7, %xmm7

	# x1 = a_jp1 - 2*a_center + a_jm1
	vmulsd %xmm0, %xmm14, %xmm8
	vsubsd %xmm8, %xmm3, %xmm8
	vaddsd %xmm4, %xmm8, %xmm8

	# x2 = a_kp1 - 2*a_center + a_km1
	vmulsd %xmm0, %xmm14, %xmm9
	vsubsd %xmm9, %xmm5, %xmm9
	vaddsd %xmm6, %xmm9, %xmm9

	vaddsd %xmm8, %xmm7, %xmm7
	vaddsd %xmm9, %xmm7, %xmm7

	vmulsd %xmm15, %xmm7, %xmm7
	vaddsd %xmm0, %xmm7, %xmm7

	movsd %xmm7, (rbp,%r10,8)

	incq %r10
	jmp .Lp1_k_loop
.Lp1_k_done:

	incq %r9
	jmp .Lp1_j_loop
.Lp1_j_done:
	incq %r8
	jmp .Lp1_i_loop
.Lp1_i_done:

	# Pass 2: A = heat(B)
	movq $1, %r8
.Lp2_i_loop:
	movq (%rsp), %rax
	cmpq %rax, %r8
	jg .Lp2_i_done
	movq $1, %r9
.Lp2_j_loop:
	movq (%rsp), %rax
	cmpq %rax, %r9
	jg .Lp2_j_done

	# src = B, dst = A
	movq %r8, %rax
	imulq %r13, %rax
	movq %r9, %r11
	imulq %r12, %r11
	addq %r11, %rax
	leaq (,%rax,8), %rax
	leaq (%r15,%rax), %rdi   # src_c = B_c
	leaq (%r14,%rax), %rbp   # dst_c = A_c

	movq %r13, %r11
	shlq $3, %r11
	leaq (%rdi,%r11), %rsi   # src_ip1
	movq %rdi, %rdx
	subq %r11, %rdx
	movq %r12, %r10
	shlq $3, %r10
	leaq (%rdi,%r10), %rcx   # src_jp1
	movq %rdi, %r11
	subq %r10, %r11          # src_jm1

	movq $1, %r10
.Lp2_k_loop:
	movq (%rsp), %rax
	cmpq %rax, %r10
	jg .Lp2_k_done

	movsd (rdi,%r10,8), %xmm0
	movsd (rsi,%r10,8), %xmm1
	movsd (rdx,%r10,8), %xmm2
	movsd (rcx,%r10,8), %xmm3
	movsd (r11,%r10,8), %xmm4
	movsd 8(rdi,%r10,8), %xmm5
	movsd -8(rdi,%r10,8), %xmm6

	vmulsd %xmm0, %xmm14, %xmm7
	vsubsd %xmm7, %xmm1, %xmm7
	vaddsd %xmm2, %xmm7, %xmm7

	vmulsd %xmm0, %xmm14, %xmm8
	vsubsd %xmm8, %xmm3, %xmm8
	vaddsd %xmm4, %xmm8, %xmm8

	vmulsd %xmm0, %xmm14, %xmm9
	vsubsd %xmm9, %xmm5, %xmm9
	vaddsd %xmm6, %xmm9, %xmm9

	vaddsd %xmm8, %xmm7, %xmm7
	vaddsd %xmm9, %xmm7, %xmm7

	vmulsd %xmm15, %xmm7, %xmm7
	vaddsd %xmm0, %xmm7, %xmm7

	movsd %xmm7, (rbp,%r10,8)

	incq %r10
	jmp .Lp2_k_loop
.Lp2_k_done:

	incq %r9
	jmp .Lp2_j_loop
.Lp2_j_done:
	incq %r8
	jmp .Lp2_i_loop
.Lp2_i_done:

	decq %rbx
	jmp .Lt_loop
.Lend_t:

	addq $8, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

.section .rodata
.align 8
.L2_0: .double 2.0
.L0_125: .double 0.125
