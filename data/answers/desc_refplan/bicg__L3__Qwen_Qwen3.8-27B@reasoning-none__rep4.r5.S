	.text
	.globl bicg
	.type bicg, @function

bicg:
	# Push callee-saved registers we will use: r12, r13, r14, r15
	pushq   %r15
	pushq   %r14
	pushq   %r13
	pushq   %r12
	pushq   %rbp
	pushq   %rbx
	pushq   %r11
	pushq   %r10

	# Arguments:
	# rdi = m, rsi = n, rdx = A, rcx = s, r8 = q, r9 = p
	# 8(%rsp+8*3) = r (after pushing, the stack frame changed)
	# Let's recalculate: after 8 pushes, the original 8(%rsp) is now 8(%rsp+8*8)
	# Actually, let me be careful.
	# Before pushes: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
	# We push r15, r14, r13, r12, rbp, rbx, r11, r10 (8 pushes)
	# So the original 8(%rsp) is now at 8(%rsp + 8*8) = 8(%rsp+64)
	movq    64(%rsp), %r10      # r10 = r

	movq    %rdi, %r12          # r12 = m
	movq    %rsi, %r13          # r13 = n
	movq    %rdx, %r14          # r14 = A base
	movq    %rcx, %r15          # r15 = s base
	movq    %r8, %rbx           # rbx = q pointer (advancing)
	# r9 = p base

	# Compute row_stride = 8*m
	movq    %r12, %r8
	salq    $3, %r8             # r8 = 8*m (row stride)

	# ============================================================
	# Clear s[0..m-1]
	# ============================================================
	movq    $0, %rcx            # rcx = j (column index)
	movq    %r15, %rdx          # rdx = s pointer (temporary)
	movq    %r12, %rax          # rax = m
	movq    %rax, %rsi          # rsi = m (for scalar loop)
	andq    $-4, %rax           # rax = m & ~3

	cmpq    %rax, %rcx
	jge     .Lclear_scalar_loop
.Lclear_vec:
	vxorps  %ymm0, %ymm0, %ymm0
	vmovupd %ymm0, (%rdx)
	addq    $32, %rdx
	addq    $4, %rcx
	cmpq    %rax, %rcx
	jl      .Lclear_vec
.Lclear_scalar_loop:
	cmpq    %rsi, %rcx
	jge     .Lclear_done
	vxorps  %xmm0, %xmm0, %xmm0
	movsd   %xmm0, (%rdx)
	addq    $8, %rdx
	addq    $1, %rcx
	jmp     .Lclear_scalar_loop
.Lclear_done:

	# ============================================================
	# Main loop: for i = 0..n-1
	# ============================================================
	movq    $0, %rax            # rax = i (row index)
	movq    %r14, %rdx          # rdx = A current row pointer
	movq    %r12, %rsi          # rsi = m
	andq    $-4, %rsi           # rsi = m & ~3 (vector boundary)

.Lrow_test:
	cmpq    %r13, %rax          # compare i with n
	jae     .Ldone

	# For this row i:
	# Broadcast r[i] into ymm3
	movsd   (%r10), %xmm3
	vbroadcastsd %xmm3, %ymm3   # ymm3 = r[i] broadcast to all 4 lanes

	# Zero accumulator for dot product
	vxorps  %ymm2, %ymm2, %ymm2

	# Inner loop over columns
	movq    $0, %rcx            # rcx = j (column index)
	cmpq    %rsi, %rcx
	jge     .Lrow_scalar_start

.Lrow_vec_loop:
	# Compute &A_row[j] = rdx + 8*rcx
	movq    %rcx, %r11
	salq    $3, %r11
	addq    %rdx, %r11          # r11 = &A_row[j]
	vmovupd %ymm4, (%r11)

	# Compute &p[j] = r9 + 8*rcx
	movq    %rcx, %r11
	salq    $3, %r11
	addq    %r9, %r11          # r11 = &p[j]
	vmovupd %ymm5, (%r11)

	# dot += A_row[j..j+3] * p[j..j+3]
	vmulps  %ymm4, %ymm5, %ymm4    # ymm4 = A_row[j..j+3] * p[j..j+3]
	vaddps  %ymm4, %ymm2, %ymm2    # ymm2 += ymm4

	# s[j..j+3] += A_row[j..j+3] * r[i]
	vmulps  %ymm4, %ymm3, %ymm4    # ymm4 = A_row[j..j+3] * r[i]
	# Compute &s[j] = r15 + 8*rcx
	movq    %rcx, %r11
	salq    $3, %r11
	addq    %r15, %r11           # r11 = &s[j]
	vmovupd %ymm0, (%r11)        # load current s[j..j+3]
	vaddps  %ymm4, %ymm0, %ymm0  # s[j..j+3] += A_row[j..j+3] * r[i]
	vmovupd %ymm0, (%r11)        # store back

	addq    $4, %rcx
	cmpq    %rsi, %rcx
	jb      .Lrow_vec_loop
	jmp     .Lrow_end

.Lrow_scalar_start:
.Lrow_scalar_loop:
	cmpq    %r12, %rcx
	jge     .Lrow_end

	# Compute &A_row[j] = rdx + 8*rcx
	movq    %rcx, %r11
	salq    $3, %r11
	addq    %rdx, %r11
	movsd   (%r11), %xmm4

	# Compute &p[j] = r9 + 8*rcx
	movq    %rcx, %r11
	salq    $3, %r11
	addq    %r9, %r11
	movsd   (%r11), %xmm5

	# dot += A_row[j] * p[j]
	mulsd   %xmm4, %xmm5
	addsd   %xmm5, %xmm2

	# s[j] += A_row[j] * r[i]
	vmulsd  %xmm4, %xmm3, %xmm4  # xmm4 = A_row[j] * r[i]
	# Compute &s[j] = r15 + 8*rcx
	movq    %rcx, %r11
	salq    $3, %r11
	addq    %r15, %r11
	movsd   (%r11), %xmm0
	addsd   %xmm4, %xmm0
	movsd   %xmm0, (%r11)

	addq    $1, %rcx
	jmp     .Lrow_scalar_loop

.Lrow_end:
	# Reduce ymm2 to scalar (sum of all 4 lanes)
	vextractf128 $1, %ymm2, %xmm1
	addpd   %xmm1, %xmm2
	haddpd  %xmm2, %xmm2
	movsd   %xmm2, (%rbx)        # q[i] = dot product

	# Advance pointers
	addq    %r8, %rdx            # A_row += 8*m
	addq    $8, %r10             # r += 1
	addq    $8, %rbx             # q += 1
	addq    $1, %rax             # i += 1

	jmp     .Lrow_test

.Ldone:
	vzeroupper

	# Pop callee-saved registers
	popq    %r10
	popq    %r11
	popq    %rbx
	popq    %rbp
	popq    %r12
	popq    %r13
	popq    %r14
	popq    %r15

	ret

	.size bicg, .-bicg
