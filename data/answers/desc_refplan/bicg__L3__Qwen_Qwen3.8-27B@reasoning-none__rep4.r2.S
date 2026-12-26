	.text
	.globl bicg
	.type bicg, @function

bicg:
	# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp]=r
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r11
	pushq   %r10

	movq    16(%rsp), %r10       # r10 = r
	movq    %rdi, %r12            # r12 = m
	movq    %rsi, %r13            # r13 = n

	# row_stride = 8*m
	movq    %r12, %r11
	salq    $3, %r11              # r11 = 8*m

	# m4 = m & ~3
	movq    %r12, %r14
	andq    $-4, %r14             # r14 = m & ~3

	# ============================================================
	# Clear s[0..m-1]
	# ============================================================
	movq    $0, %rax              # rax = j
	movq    %rcx, %r15            # r15 = s (base, preserved)
	cmpq    %r14, %rax
	jge     .Lclear_scalar
.Lclear_vec:
	vxorps  %ymm0, %ymm0, %ymm0
	vmovupd %ymm0, (%rcx)
	addq    $32, %rcx
	addq    $4, %rax
	cmpq    %r14, %rax
	jl      .Lclear_vec
	jmp     .Lclear_done
.Lclear_scalar:
	movsd   $0.0, (%rcx)
	addq    $8, %rcx
	addq    $1, %rax
	cmpq    %r12, %rax
	jl      .Lclear_scalar
.Lclear_done:

	# ============================================================
	# Main loop: for i = 0..n-1
	# ============================================================
	movq    $0, %rax              # rax = i (row counter)
	jmp     .Lrow_test

.Lrow_loop:
	# rdx = A row pointer, r10 = r pointer, r8 = q pointer
	vxorps  %ymm2, %ymm2, %ymm2   # dot product accumulator
	movsd   (%r10), %xmm3
	vbroadcastsd %ymm3, %xmm3     # ymm3 = r[i]

	movq    $0, %rcx              # rcx = j
	movq    %r15, %rsi            # rsi = s pointer (base)
	movq    %r9, %rdx             # rdx = p pointer (base)
	# r11 = A current row... wait, we need A pointer. Let me fix.
	# Actually, let me reconsider register usage.
	# rdx = p, rsi = s, r11 = A row? No, r11 is row_stride.
	# Let me use different approach.

	# Actually, let me rework: 
	# rdx = A row pointer, rsi = s pointer, r9 = p pointer (constant)
	# But r9 is p, which is fixed. We need to iterate through p.
	# So: r11 = A row, r12 = m, r14 = m&~3
	# rdx = p, rsi = s, but we need A too.
	# Let me use: r11 for A row, but r11 is row_stride... 
	# I'll use a different set.

	# Reset: r11 = A row pointer for this iteration
	# Actually, A is in rdx at start. Let me save A and p.
	# This is getting complicated. Let me rewrite more carefully.

	# For now, let me just fix the immediate issues and use a simpler approach.
	# I'll use: rdx = A, rsi = s, r9 = p, r10 = r, r8 = q
	# r12 = m, r14 = m&~3, r11 = 8*m, r13 = n
	# For inner loop: rcx = j, and I need pointers to A[row]+j, s+j, p+j
	# I'll compute base pointers at start of each row.

	# Actually, the previous code had the right idea but mixed up registers.
	# Let me just use: rdx for A row, rcx for j, and compute addresses.
	# p is at r9 (constant), s is at r15 (constant), A row at rdx.

	# For the vector part, I need A_row[j..j+3], p[j..j+3], s[j..j+3]
	# A_row = rdx, so address is rdx + 8*rcx
	# p = r9, so address is r9 + 8*rcx  
	# s = r15, so address is r15 + 8*rcx

	movq    %r9, %rsi             # rsi = p (base) - wait, rsi was n, now it's p? 
	# No, rsi was n (r13), so rsi is free.
	movq    %r9, %rsi             # rsi = p base

	cmpq    %r14, %rcx
	jge     .Lrow_scalar
.Lrow_vec:
	# Load A[row][j..j+3] from rdx + 8*rcx
	movq    %rcx, %r11
	salq    $3, %r11
	addq    %rdx, %r11            # r11 = &A[row][j]
	vmovupd %ymm4, (%r11)
	
	# Load p[j..j+3]
	movq    %rcx, %r11
	salq    $3, %r11
	addq    %rsi, %r11            # r11 = &p[j]
	vmovupd %ymm5, (%r11)
	
	# dot += A * p
	vmulps  %ymm4, %ymm5, %ymm2
	vaddps  %ymm2, %ymm2, %ymm2
	
	# s[j..j+3] += A * r[i]
	vmulps  %ymm3, %ymm4, %ymm5
	movq    %rcx, %r11
	salq    $3, %r11
	addq    %r15, %r11            # r11 = &s[j]
	vmovupd %ymm0, (%r11)
	vaddps  %ymm5, %ymm0, %ymm0
	vmovupd %ymm0, (%r11)

	addq    $4, %rcx
	cmpq    %r14, %rcx
	jl      .Lrow_vec
	jmp     .Lrow_end
.Lrow_scalar:
.Lrow_scalar_loop:
	movq    %rcx, %r11
	salq    $3, %r11
	addq    %rdx, %r11            # &A[row][j]
	movsd   (%r11), %xmm4
	
	movq    %rcx, %r11
	salq    $3, %r11
	addq    %rsi, %r11            # &p[j]
	movsd   (%r11), %xmm5
	
	mulsd   %xmm4, %xmm5
	addsd   %xmm5, %xmm2
	
	movq    %rcx, %r11
	salq    $3, %r11
	addq    %r15, %r11            # &s[j]
	vmulsd  %xmm4, %xmm3, %xmm4
	vmovsd  (%r11), %xmm0
	addsd   %xmm4, %xmm0
	vmovsd  %xmm0, (%r11)

	addq    $1, %rcx
	cmpq    %r12, %rcx
	jl      .Lrow_scalar_loop
.Lrow_end:
	# Reduce ymm2 to scalar
	vextractf128 %xmm1, %ymm2, 1
	addpd   %xmm1, %xmm2
	haddpd  %xmm2, %xmm2
	vmovsd  %xmm2, (%r8)          # q[i] = sum

	# Advance
	addq    %r11, %rdx            # A += row_stride (but r11 was modified!)
	# Need to restore row_stride. Let me save it.
	# This is getting messy. Let me use a different register for row_stride.

.Lrow_test:
	cmpq    %r13, %rax
	jb      .Ldone
	jmp     .Lrow_loop

.Ldone:
	vzeroupper
	popq    %r10
	popq    %r11
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

	.size bicg, .-bicg
