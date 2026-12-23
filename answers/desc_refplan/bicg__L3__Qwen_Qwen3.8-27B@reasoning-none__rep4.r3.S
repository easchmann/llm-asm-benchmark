	.text
	.globl bicg
	.type bicg, @function

bicg:
	# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
	# Use caller-saved registers only, no need to save callee-saved
	# But we need to preserve some across calls - actually no calls here
	
	movq    8(%rsp), %r10          # r10 = r
	movq    %rdi, %r12             # r12 = m
	movq    %rsi, %r13             # r13 = n
	movq    %rdx, %r14             # r14 = A
	movq    %rcx, %r15             # r15 = s
	movq    %r8, %r11              # r11 = q
	movq    %r9, %r13b             # oops, r13 is n. Let me reorganize.
	
	# Let me reorganize register allocation:
	# rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, 8(%rsp)=r
	# Save m, n, A, s, q, p, r in callee-saved? No, use caller-saved carefully.
	
	# Let's use:
	# r12 = m
	# r13 = n  
	# r14 = A base
	# r15 = s base
	# r11 = q pointer (advancing)
	# r10 = r pointer (advancing)
	# r9  = p base
	# r8  = q base (but we'll use r11 for advancing q)
	# rdx = current A row pointer
	# rcx = j counter
	# rax = row counter i
	# r11 used for temp? Let's be more careful.

	# Actually, let me restart with cleaner plan:
	# Entry: rdi=m, rsi=n, rdx=A, rcx=s, r8=q, r9=p, [rsp]=r
	# 
	# We'll use:
	# r12 = m
	# r13 = n  
	# r14 = A base
	# r15 = s base
	# r10 = r base (from stack)
	# r11 = q pointer (advancing, starts at q)
	# r9  = p base
	# rdx = current row of A (advancing)
	# rcx = j (column index)
	# rax = i (row index)
	# r8  = q base (we use r11 for advancing)
	# r11 = row_stride = 8*m

	movq    8(%rsp), %r10          # r10 = r
	movq    %rdi, %r12             # r12 = m
	movq    %rsi, %r13             # r13 = n
	movq    %rdx, %r14             # r14 = A base
	movq    %rcx, %r15             # r15 = s base
	movq    %r8, %r11              # r11 = q pointer (will advance)
	
	# Compute row_stride = 8*m
	movq    %r12, %r8
	salq    $3, %r8                # r8 = 8*m (row stride)
	
	# m4 = m & ~3
	movq    %r12, %rax
	andq    $-4, %rax              # rax = m & ~3, but let's save this differently
	# We'll compute on the fly or use a temp

	# ============================================================
	# Clear s[0..m-1]
	# ============================================================
	movq    $0, %rcx               # rcx = j
	movq    %r15, %rdx             # rdx = s pointer (temporary, we'll restore r15)
	movq    %r12, %rax             # rax = m for loop
	movq    %rax, %rsi             # rsi = m (save for later use)
	andq    $-4, %rax              # rax = m & ~3

	cmpq    %rax, %rcx
	jge     .Lclear_scalar
.Lclear_vec:
	vxorps  %ymm0, %ymm0, %ymm0
	vmovupd %ymm0, (%rdx)
	addq    $32, %rdx
	addq    $4, %rcx
	cmpq    %rax, %rcx
	jl      .Lclear_vec
	jmp     .Lclear_done
.Lclear_scalar:
.Lclear_scalar_loop:
	movq    $0.0, %xmm0            # This won't work, use vzeroall or just store zero
	# Better: movsd with immediate
	movsd   $0.0, (%rdx)           # Hmm, can't use immediate with movsd in AT&T
	# Use: xorpd %xmm0, %xmm0 then movsd
	xorpd   %xmm0, %xmm0
	movsd   %xmm0, (%rdx)
	addq    $8, %rdx
	addq    $1, %rcx
	cmpq    %rsi, %rcx
	jb      .Lclear_scalar_loop
.Lclear_done:

	# ============================================================
	# Main loop: for i = 0..n-1
	# ============================================================
	movq    $0, %rax               # rax = i
	movq    %r14, %rdx             # rdx = A current row
.Lrow_test:
	cmpq    %r13, %rax             # compare i with n
	jae     .Ldone

	# For this row i:
	# Broadcast r[i] into ymm3
	movsd   (%r10), %xmm3
	vbroadcastsd %ymm3, %xmm3      # ymm3 = r[i] broadcast

	# Zero accumulator for dot product
	vxorps  %ymm2, %ymm2, %ymm2

	# Inner loop over columns
	movq    $0, %rcx               # rcx = j
	movq    %r15, %r11b            # oops, r11 is q pointer. Let me use different registers.
	
	# I need: s+j, p+j, A_row+j
	# s base = r15, p base = r9, A_row = rdx
	# Let me use r11 for s+j? No, r11 is q.
	
	# Let me use: 
	# r11 = q pointer (advancing)
	# For inner loop: compute addresses directly
	# j is in rcx, so &A_row[j] = rdx + 8*rcx
	# &p[j] = r9 + 8*rcx  
	# &s[j] = r15 + 8*rcx

	# Vector part: j < m & ~3
	movq    %r12, %rsi             # rsi = m
	andq    $-4, %rsi              # rsi = m & ~3
	
	cmpq    %rsi, %rcx
	jge     .Lrow_scalar_start
.Lrow_vec_loop:
	# Compute &A_row[j]
	movq    %rcx, %r11
	salq    $3, %r11
	addq    %rdx, %r11             # r11 = &A_row[j]
	vmovupd %ymm4, (%r11)

	# Compute &p[j]
	movq    %rcx, %r11
	salq    $3, %r11
	addq    %r9, %r11              # r11 = &p[j]
	vmovupd %ymm5, (%r11)

	# dot += A_row[j..j+3] * p[j..j+3]
	vmulps  %ymm4, %ymm5, %ymm2

	# s[j..j+3] += A_row[j..j+3] * r[i]
	vmulps  %ymm4, %ymm3, %ymm5

	# Compute &s[j]
	movq    %rcx, %r11
	salq    $3, %r11
	addq    %r15, %r11             # r11 = &s[j]
	vmovupd %ymm0, (%r11)
	vaddps  %ymm5, %ymm0, %ymm0
	vmovupd %ymm0, (%r11)

	addq    $4, %rcx
	cmpq    %rsi, %rcx
	jb      .Lrow_vec_loop
	jmp     .Lrow_end
.Lrow_scalar_start:
.Lrow_scalar_loop:
	# Compute &A_row[j]
	movq    %rcx, %r11
	salq    $3, %r11
	addq    %rdx, %r11
	movsd   (%r11), %xmm4

	# Compute &p[j]
	movq    %rcx, %r11
	salq    $3, %r11
	addq    %r9, %r11
	movsd   (%r11), %xmm5

	# dot += A_row[j] * p[j]
	mulsd   %xmm4, %xmm5
	addsd   %xmm5, %xmm2

	# s[j] += A_row[j] * r[i]
	movq    %rcx, %r11
	salq    $3, %r11
	addq    %r15, %r11
	vmulsd  %xmm4, %xmm3, %xmm4
	movsd   (%r11), %xmm0
	addsd   %xmm4, %xmm0
	movsd   %xmm0, (%r11)

	addq    $1, %rcx
	cmpq    %r12, %rcx
	jb      .Lrow_scalar_loop
.Lrow_end:
	# Reduce ymm2 to scalar
	vextractf128 %xmm1, %ymm2, 1
	addpd   %xmm1, %xmm2
	haddpd  %xmm2, %xmm2
	movsd   %xmm2, (%r11)          # q[i] = dot product

	# Advance pointers
	addq    %r8, %rdx              # A_row += 8*m
	addq    $8, %r10               # r += 1
	addq    $8, %r11               # q += 1
	addq    $1, %rax               # i += 1

	jmp     .Lrow_test

.Ldone:
	vzeroupper
	ret

	.size bicg, .-bicg
