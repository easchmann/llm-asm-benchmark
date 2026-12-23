	.text
	.globl mm2
	.type mm2, @function

mm2:
	# Prologue
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	movq    %rdi, %r12    # ni
	movq    %rsi, %r13    # nj
	movq    %rdx, %r14    # nk
	movq    %rcx, %r15    # nl

	# After 6 pushes, the stack layout for arguments is:
	# [rsp+0]  = return address
	# [rsp+8]  = arg 7 (tmp)
	# [rsp+16] = arg 8 (A)
	# [rsp+24] = arg 9 (B)
	# [rsp+32] = arg 10 (C)
	# [rsp+40] = arg 11 (D)
	movq    8(%rsp), %rbx   # tmp
	movq    16(%rsp), %r8   # A
	movq    24(%rsp), %r9   # B
	movq    32(%rsp), %r10  # C
	movq    40(%rsp), %r11  # D

	# alpha in xmm0, beta in xmm1.
	# Save alpha to xmm2, beta to xmm3 for stability during calculations.
	movsd   %xmm0, %xmm2
	movsd   %xmm1, %xmm3

	# ------------------------------------------------------------------
	# Phase 1: tmp = alpha * A * B
	# ni x nj result
	# ------------------------------------------------------------------
	movl    $0, %esi        # i = 0

.Lp1_i:
	cmpq    %r12, %rsi
	jge     .Lp2_start      # if i >= ni, go to phase 2

	# A_row_ptr = A + i * nk * 8
	movq    %r14, %rax
	salq    $3, %rax        # nk * 8
	mulq    %rsi            # (nk * 8) * i
	leaq    (%r8, %rax), %rdx   # rdx = A_row_ptr

	# tmp_row_ptr = tmp + i * nj * 8
	movq    %r13, %rax
	salq    $3, %rax        # nj * 8
	mulq    %rsi            # (nj * 8) * i
	leaq    (%rbx, %rax), %rcx  # rcx = tmp_row_ptr

	movl    $0, %edi        # j = 0

.Lp1_j:
	cmpq    %r13, %rdi
	jge     .Lp1_next_i     # if j >= nj, next i

	# acc = 0.0
	vxorps  %xmm4, %xmm4, %xmm4

	movl    $0, %eax        # k = 0

.Lp1_k:
	cmpq    %r14, %rax
	jge     .Lp1_store      # if k >= nk, store result

	# a = A_row_ptr[k]
	# Address: rdx + k * 8
	movsd   8(%rdx, %rax), %xmm5

	# b = B[k][j]
	# Address: B + k * (nj * 8) + j * 8
	# Calculate offset for B
	movq    %r13, %rbp      # nj
	salq    $3, %rbp        # nj * 8
	mulq    %rax            # (nj * 8) * k
	# Offset is in bytes: k * (nj * 8) + j * 8
	# We have (nj * 8) * k in rbp.
	# We need to add j * 8.
	# j is in edi.
	salq    $3, %rdi        # j * 8 (temporarily overwrite rdi, we'll restore later or use another way)
	# Wait, I need to restore rdi. Let's use a different approach for offset.
	# rbp = (nj * 8) * k
	# We need to add j * 8.
	# Let's re-calculate cleanly.
	# Actually, using movq %rdi is tricky if we modify it.
	# Let's do:
	# offset_bytes = k * (nj * 8) + j * 8
	# We have rbp = k * (nj * 8).
	# We need to add j * 8.
	# Let's use %rax for j * 8? No, rax is k.
	# Let's use %rdx? No, rdx is A_row.
	# Let's use %r11? No, D ptr.
	# Let's just compute the full address in rbp.
	# rbp = B + k*(nj*8) + j*8
	# We have rbp = k*(nj*8).
	# We need to add j*8.
	# Let's save j in a register we can use?
	# We can use %r8? No, A.
	# %r9? No, B.
	# %r10? No, C.
	# We can use the fact that we can just add to rbp.
	# But we need j*8.
	# Let's re-arrange.
	# Before the loop, we have j in rdi.
	# In the loop, k is in rax.
	# Let's compute addr = B + k*nj*8 + j*8.
	# We can do:
	# movq %r13, %rbp
	# salq $3, %rbp
	# mulq %rax, %rbp
	# leaq (%rbp, %rdi, 8), %rbp  # This is valid: (base + index*scale)
	# Yes! SIB encoding allows this.
	
	# So:
	movq    %r13, %rbp      # nj
	salq    $3, %rbp        # nj * 8
	mulq    %rax, %rbp      # (nj * 8) * k
	leaq    (%rbp, %rdi, 8), %rbp  # rbp = B + k*(nj*8) + j*8

	movsd   (%r9, %rbp), %xmm6   # b = B[k][j]

	# acc += a * b
	vmulsd  %xmm5, %xmm6, %xmm6
	vaddsd  %xmm6, %xmm4, %xmm4

	incl    %eax
	jmp     .Lp1_k

.Lp1_store:
	# result = alpha * acc
	vmulsd  %xmm2, %xmm4, %xmm4

	# tmp_row_ptr[j] = result
	# Address: rcx + j * 8
	vmovsd  %xmm4, (%rcx, %rdi, 8)

	incl    %rdi
	jmp     .Lp1_j

.Lp1_next_i:
	incl    %rsi
	jmp     .Lp1_i

	# ------------------------------------------------------------------
	# Phase 2: D = beta * D + tmp * C
	# ni x nl result
	# ------------------------------------------------------------------
.Lp2_start:
	movl    $0, %esi        # i = 0

.Lp2_i:
	cmpq    %r12, %rsi
	jge     .Lend           # if i >= ni, done

	# tmp_row_ptr = tmp + i * nj * 8
	movq    %r13, %rax
	salq    $3, %rax        # nj * 8
	mulq    %rsi
	leaq    (%rbx, %rax), %rcx  # rcx = tmp_row_ptr

	# D_row_ptr = D + i * nl * 8
	movq    %r15, %rax
	salq    $3, %rax        # nl * 8
	mulq    %rsi
	leaq    (%r11, %rax), %rdx  # rdx = D_row_ptr

	movl    $0, %edi        # j = 0

.Lp2_j:
	cmpq    %r15, %rdi
	jge     .Lp2_next_i     # if j >= nl, next i

	# d_val = D_row_ptr[j]
	# Address: rdx + j * 8
	movsd   (%rdx, %rdi, 8), %xmm4

	# d_val *= beta
	vmulsd  %xmm3, %xmm4, %xmm4

	# acc = 0.0
	vxorps  %xmm5, %xmm5, %xmm5

	movl    $0, %eax        # k = 0

.Lp2_k:
	cmpq    %r13, %rax
	jge     .Lp2_store      # if k >= nj, store result

	# t = tmp_row_ptr[k]
	# Address: rcx + k * 8
	movsd   (%rcx, %rax, 8), %xmm6

	# c = C[k][j]
	# Address: C + k * (nl * 8) + j * 8
	movq    %r15, %rbp      # nl
	salq    $3, %rbp        # nl * 8
	mulq    %rax, %rbp      # (nl * 8) * k
	leaq    (%rbp, %rdi, 8), %rbp  # rbp = C + k*(nl*8) + j*8

	movsd   (%r10, %rbp), %xmm7   # c

	# acc += t * c
	vmulsd  %xmm6, %xmm7, %xmm7
	vaddsd  %xmm7, %xmm5, %xmm5

	incl    %eax
	jmp     .Lp2_k

.Lp2_store:
	# d_val += acc
	vaddsd  %xmm5, %xmm4, %xmm4

	# D_row_ptr[j] = d_val
	vmovsd  %xmm4, (%rdx, %rdi, 8)

	incl    %rdi
	jmp     .Lp2_j

.Lp2_next_i:
	incl    %rsi
	jmp     .Lp2_i

	# ------------------------------------------------------------------
	# Epilogue
	# ------------------------------------------------------------------
.Lend:
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	vzeroupper
	ret

	.size mm2, .-mm2

	.section .note.GNU-stack,"",@progbits
