	.text
	.globl bicg
	.type bicg, @function

bicg:
	# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp]=r
	movq  8(%rsp), %r10      # r10 = r
	movq  %rdi, %rbx          # rbx = m
	movq  %rsi, %r12          # r12 = n

	# row_stride = 8*m
	movq  %rbx, %r11
	salq  $3, %r11            # r11 = 8*m

	# m4 = m & ~3
	movq  %rbx, %r13
	andq  $-4, %r13           # r13 = m & -4

	# ============================================================
	# Clear s[0..m-1]
	# ============================================================
	movq  $0, %rax            # rax = j
	movq  %rcx, %r14          # r14 = s (base, preserved)
	cmpq  %r13, %rax
	jge   .Lclear_scalar
.Lclear_vec:
	vxorps %ymm0, %ymm0, %ymm0
	vmovupd %ymm0, (%rcx)
	addq  $32, %rcx
	addq  $4, %rax
	cmpq  %r13, %rax
	jl    .Lclear_vec
	jmp   .Lclear_done
.Lclear_scalar:
	movsd  $0.0, (%rcx)
	addq  $8, %rcx
	addq  $1, %rax
	cmpq  %rbx, %rax
	jl    .Lclear_scalar
.Lclear_done:

	# ============================================================
	# Main loop: for i = 0..n-1
	# ============================================================
	movq  %r12, %rax          # rax = i (row counter)
	jmp   .Lrow_test

.Lrow_loop:
	# rdx = A row pointer, r10 = r pointer, r8 = q pointer
	vxorps %ymm2, %ymm2, %ymm2    # dot product accumulator
	movsd  (%r10), %xmm3
	vbroadcastsd %ymm3, %xmm3    # ymm3 = r[i]

	movq  $0, %rcx            # rcx = j
	movq  %r14, %r15           # r15 = s pointer (base)
	movq  %r9, %rsi            # rsi = p pointer (base)
	# rdx = A current row

	cmpq  %r13, %rcx
	jge   .Lrow_scalar
.Lrow_vec:
	vmovupd %ymm4, (%rdx)
	vmovupd %ymm5, (%rsi)
	vmulps  %ymm5, %ymm4, %ymm2
	vaddps  %ymm2, %ymm2, %ymm2

	vmulps  %ymm3, %ymm4, %ymm5
	vmovupd %ymm0, (%r15)
	vaddps  %ymm5, %ymm0, %ymm0
	vmovupd %ymm0, (%r15)

	addq  $32, %rdx
	addq  $32, %rsi
	addq  $32, %r15
	addq  $4, %rcx
	cmpq  %r13, %rcx
	jl    .Lrow_vec
	jmp   .Lrow_end
.Lrow_scalar:
.Lrow_scalar_loop:
	movsd  (%rdx), %xmm4
	movsd  (%rsi), %xmm5
	mulsd  %xmm5, %xmm4
	vaddsd %xmm4, %ymm2, %ymm2

	mulsd  %ymm3, %xmm4, %xmm4
	vmovsd  (%r15), %xmm0
	vaddsd  %xmm4, %xmm0, %xmm0
	vmovsd  %xmm0, (%r15)

	addq  $8, %rdx
	addq  $8, %rsi
	addq  $8, %r15
	addq  $1, %rcx
	cmpq  %rbx, %rcx
	jl    .Lrow_scalar_loop
.Lrow_end:
	# Reduce ymm2
	vmovupd %ymm2, -32(%rsp)   # spill 4 doubles
	movsd  -32(%rsp), %xmm0
	movsd  -24(%rsp), %xmm1
	addsd  %xmm1, %xmm0
	movsd  -16(%rsp), %xmm1
	addsd  %xmm1, %xmm0
	movsd  -8(%rsp), %xmm1
	addsd  %xmm1, %xmm0
	vmovsd %xmm0, (%r8)

	# Advance
	addq  %r11, %rdx            # A += row_stride
	addq  $8, %r10             # r += 8
	addq  $8, %r8              # q += 8
	addq  $1, %rax

.Lrow_test:
	cmpq  %r12, %rax
	jb    .Ldone
	jmp   .Lrow_loop

.Ldone:
	vzeroupper
	ret

	.size bicg, .-bicg
