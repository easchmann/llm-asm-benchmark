	.text
	.globl gemver
	.type gemver, @function

gemver:
	# System V x86-64 calling convention
	# rdi=n, rsi=A, rdx=u1, rcx=v1, r8=u2, r9=v2
	# xmm0=alpha, xmm1=beta
	# [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z

	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# Save arguments before clobbering
	movq    %rdi,   %r15    # n
	movq    %rsi,   %r13    # A
	movq    %rdx,   %r14    # u1
	movq    %rcx,   %rbx    # v1
	movq    %r8,    %r12    # u2
	movq    %r9,    %r10    # v2

	# Load w, x, y, z from stack (original rsp + 40 now)
	movq    48(%rsp), %r11  # w
	movq    56(%rsp), %rax  # x
	movq    64(%rsp), %rcx  # y
	movq    72(%rsp), %rdx  # z

	# xmm0 = alpha, xmm1 = beta (preserved)

	# ===== Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] for all i,j =====
	movq    $0, %r8     # r8 = row index i
	movq    %r15, %r9   # r9 = n (for comparison)

.Lstep1_row_loop:
	cmpq    %r9, %r8
	jge     .Lstep1_done

	# i = r8
	# Load u1[i] and u2[i]
	movsd   0(,%r14,8), %xmm2
	movsd   0(,%r8,8), %xmm3
	vbroadcastsd %xmm2, %ymm4    # ymm4 = u1[i] broadcast
	vbroadcastsd %xmm3, %ymm5    # ymm5 = u2[i] broadcast

	# Compute &A[i][0]
	movq    %r8, %rax
	imulq   %r15, %rax
	shlq    $3, %rax
	addq    %r13, %rax          # rax = &A[i][0]
	movq    %rax, %rsi          # rsi = &A[i][0]

	# Process n columns
	movq    %r15, %r9
	shrq    $2, %r9             # r9 = n/4 vectors
	movq    $0, %rcx            # rcx = 0 (vector loop counter)

.Lstep1_vec_loop:
	cmpq    %r9, %rcx
	jge     .Lstep1_tail

	# Load 4 doubles from v1 and v2
	leaq    0(,%rcx,32), %rax   # rax = rcx*32
	addq    %rbx, %rax          # rax = &v1[rcx*4]
	vmovupd 0(%rax), %ymm6       # ymm6 = v1[rcx*4..rcx*4+3]

	leaq    0(,%rcx,32), %rax   # rax = rcx*32
	addq    %r10, %rax          # rax = &v2[rcx*4]
	vmovupd 0(%rax), %ymm7       # ymm7 = v2[rcx*4..rcx*4+3]

	# A[i][rcx*4..] += u1[i]*v1[rcx*4..] + u2[i]*v2[rcx*4..]
	vmulpd  %ymm4, %ymm6, %ymm6  # ymm6 = u1[i] * v1[rcx*4..]
	vmulpd  %ymm5, %ymm7, %ymm7  # ymm7 = u2[i] * v2[rcx*4..]
	vaddpd  %ymm6, %ymm7, %ymm6  # ymm6 = sum
	vmovupd 0(%rsi), %ymm2
	vaddpd  %ymm2, %ymm6, %ymm2
	vmovupd %ymm2, 0(%rsi)

	addq    $32, %rsi
	incl    %rcx
	jmp     .Lstep1_vec_loop

.Lstep1_tail:
	# Handle remaining n%4 columns
	movq    %r15, %rax
	andq    $3, %rax            # rax = n%4
	cmpq    $0, %rax
	je      .Lstep1_next_row
	movq    %rax, %r9           # r9 = tail count
	movq    $0, %rcx            # rcx = tail index

.Lstep1_tail_loop:
	cmpq    %r9, %rcx
	jge     .Lstep1_next_row

	# j = (n/4)*4 + rcx
	movq    %r15, %r12
	shrq    $2, %r12
	shlq    $3, %r12            # r12 = (n/4)*4*8 bytes
	addq    %rsi, %r12          # r12 = &A[i][(n/4)*4]
	movq    %rcx, %rax
	shlq    $3, %rax
	addq    %r12, %rax          # rax = &A[i][j]

	# A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	movq    %r15, %r12
	shrq    $2, %r12
	shlq    $2, %r12            # r12 = (n/4)*4
	addq    %rcx, %r12          # r12 = j
	leaq    0(,%r12,8), %r12    # r12 = j*8
	addq    %rbx, %r12          # r12 = &v1[j]
	movsd   0(%r12), %ymm6
	vmulsd  %ymm4, %ymm6, %ymm6  # u1[i]*v1[j] in low

	leaq    0(,%r12,8), %r12    # r12 = j*8 (reset from &v1[j])
	# Wait, r12 is now &v1[j], not j*8. Let me recompute.
	movq    %r15, %r12
	shrq    $2, %r12
	shlq    $2, %r12            # r12 = (n/4)*4
	addq    %rcx, %r12          # r12 = j
	leaq    0(,%r12,8), %r12    # r12 = j*8
	addq    %r10, %r12          # r12 = &v2[j]
	movsd   0(%r12), %ymm7
	vmulsd  %ymm5, %ymm7, %ymm7  # u2[i]*v2[j] in low

	vaddsd  %ymm6, %ymm7, %ymm6

	vmovsd  0(%rax), %ymm2
	vaddsd  %ymm6, %ymm2, %ymm2
	vmovsd  %ymm2, 0(%rax)

	incl    %rcx
	jmp     .Lstep1_tail_loop

.Lstep1_next_row:
	addq    $1, %r8
	jmp     .Lstep1_row_loop

.Lstep1_done:
	# ===== Step 2: x[c] += beta * (A^T y)[c] = beta * sum_i A[i][c]*y[i] =====
	# For each row i of A, for each col c: x[c] += beta * y[i] * A[i][c]
	movq    $0, %r8            # r8 = i
	movq    %r15, %r9          # r9 = n

.Lstep2_row_loop:
	cmpq    %r9, %r8
	jge     .Lstep2_done

	# i = r8
	movsd   0(,%rcx,8), %xmm2   # y[i]
	vmulsd  %xmm1, %xmm2, %xmm2 # beta * y[i]
	vbroadcastsd %xmm2, %ymm4   # ymm4 = beta*y[i] broadcast

	# &A[i][0]
	movq    %r8, %rax
	imulq   %r15, %rax
	shlq    $3, %rax
	addq    %r13, %rax
	movq    %rax, %rsi          # rsi = &A[i][0]

	# Process n columns
	movq    %r15, %r9
	shrq    $2, %r9             # r9 = n/4
	movq    $0, %rcx            # rcx = col vector index

.Lstep2_vec_loop:
	cmpq    %r9, %rcx
	jge     .Lstep2_tail

	# Load 4 elements from A[i][rcx*4..]
	leaq    0(,%rcx,32), %rax   # rax = rcx*32
	addq    %rsi, %rax
	vmovupd 0(%rax), %ymm6

	# x[rcx*4..] += ymm4 * A[i][rcx*4..]
	vmulpd  %ymm4, %ymm6, %ymm6
	leaq    0(,%rcx,32), %rax   # rax = rcx*32
	addq    %rax, %rax          # rax = rcx*64? No, we need byte offset
	# Actually, x is an array of doubles, so byte offset = rcx*4*8 = rcx*32
	leaq    0(,%rcx,32), %rax   # rax = rcx*32
	addq    %rax, %rax          # No, we want to add to x base
	# x base is in... we need to reload or keep it. Let's use r11 for x? No, r11=w.
	# Let me use a different approach: keep x in a register.
	# Actually, I'll reload x each time for simplicity, or use rdi as temp.
	# Better: store x pointer in rdi (caller-saved, we can use it)
	movq    56(%rsp), %rdi      # rdi = x pointer
	leaq    0(,%rcx,32), %rax   # rax = rcx*32
	addq    %rdi, %rax
	vmovupd 0(%rax), %ymm2
	vaddpd  %ymm6, %ymm2, %ymm2
	vmovupd %ymm2, 0(%rax)

	incl    %rcx
	jmp     .Lstep2_vec_loop

.Lstep2_tail:
	movq    %r15, %rax
	andq    $3, %rax            # rax = n%4
	cmpq    $0, %rax
	je      .Lstep2_next_row
	movq    %rax, %r9           # r9 = tail count
	movq    $0, %rcx

.Lstep2_tail_loop:
	cmpq    %r9, %rcx
	jge     .Lstep2_next_row

	# j = (n/4)*4 + rcx
	movq    %r15, %r12
	shrq    $2, %r12
	shlq    $2, %r12
	addq    %rcx, %r12          # r12 = j

	# A[i][j]
	movq    %r8, %rax
	imulq   %r15, %rax
	addq    %r12, %rax
	shlq    $3, %rax
	addq    %r13, %rax          # rax = &A[i][j]
	movsd   0(%rax), %ymm6

	# x[j] += beta*y[i]*A[i][j]
	movq    %r12, %rax
	shlq    $3, %rax
	movq    56(%rsp), %rdi      # rdi = x pointer
	addq    %rdi, %rax
	movsd   0(%rax), %ymm2
	vmulsd  %ymm4, %ymm6, %ymm6
	vaddsd  %ymm2, %ymm6, %ymm2
	vmovsd  %ymm2, 0(%rax)

	incl    %rcx
	jmp     .Lstep2_tail_loop

.Lstep2_next_row:
	addq    $1, %r8
	jmp     .Lstep2_row_loop

.Lstep2_done:
	# ===== Step 3: x[c] += z[c] =====
	movq    %r15, %r9
	shrq    $2, %r9             # r9 = n/4
	movq    $0, %rcx
	movq    56(%rsp), %rdi      # rdi = x pointer
	movq    72(%rsp), %rsi      # rsi = z pointer

.Lstep3_vec_loop:
	cmpq    %r9, %rcx
	jge     .Lstep3_tail
	leaq    0(,%rcx,32), %rax   # rax = rcx*32
	addq    %rsi, %rax
	vmovupd 0(%rax), %ymm2
	leaq    0(,%rcx,32), %rax   # rax = rcx*32
	addq    %rdi, %rax
	vmovupd 0(%rax), %ymm6
	vaddpd  %ymm2, %ymm6, %ymm6
	vmovupd %ymm6, 0(%rax)
	incl    %rcx
	jmp     .Lstep3_vec_loop

.Lstep3_tail:
	movq    %r15, %rax
	andq    $3, %rax
	cmpq    $0, %rax
	je      .Lstep3_done
	movq    %rax, %r9
	movq    $0, %rcx
.Lstep3_tail_loop:
	cmpq    %r9, %rcx
	jge     .Lstep3_done
	movq    %r15, %r12
	shrq    $2, %r12
	shlq    $2, %r12
	addq    %rcx, %r12
	shlq    $3, %r12
	addq    72(%rsp), %r12      # r12 = &z[j]
	movsd   0(%r12), %xmm2
	movq    %r12, %rax
	subq    72(%rsp), %rax
	addq    56(%rsp), %rax      # rax = &x[j]
	movsd   0(%rax), %xmm6
	vaddsd  %xmm2, %xmm6, %xmm6
	vmovsd  %xmm6, 0(%rax)
	incl    %rcx
	jmp     .Lstep3_tail_loop
.Lstep3_done:

	# ===== Step 4: w[i] += alpha * (A * x_updated)[i] =====
	# For each i: dot = sum_j A[i][j]*x[j]; w[i] += alpha*dot
	movq    $0, %r8
	movq    %r15, %r9
	movq    56(%rsp), %rdi      # rdi = x pointer
	movq    48(%rsp), %rsi      # rsi = w pointer

.Lstep4_row_loop:
	cmpq    %r9, %r8
	jge     .Lstep4_done

	# i = r8
	movq    %r8, %rax
	imulq   %r15, %rax
	shlq    $3, %rax
	addq    %r13, %rax
	movq    %rax, %rdx          # rdx = &A[i][0]

	# Compute dot product of A[i][0..n-1] with x[0..n-1]
	vpxor   %ymm2, %ymm2, %ymm2   # ymm2 = 0 (accumulator)

	movq    %r15, %r9
	shrq    $2, %r9
	movq    $0, %rcx

.Lstep4_vec_loop:
	cmpq    %r9, %rcx
	jge     .Lstep4_tail
	leaq    0(,%rcx,32), %rax
	addq    %rdx, %rax
	vmovupd 0(%rax), %ymm4       # A[i][rcx*4..]
	leaq    0(,%rcx,32), %rax
	addq    %rdi, %rax
	vmovupd 0(%rax), %ymm5       # x[rcx*4..]
	vmulpd  %ymm4, %ymm5, %ymm4
	vaddpd  %ymm4, %ymm2, %ymm2
	incl    %rcx
	jmp     .Lstep4_vec_loop

.Lstep4_tail:
	movq    %r15, %rax
	andq    $3, %rax
	cmpq    $0, %rax
	je      .Lstep4_reduce
	movq    %rax, %r9
	movq    $0, %rcx
.Lstep4_tail_loop:
	cmpq    %r9, %rcx
	jge     .Lstep4_reduce
	movq    %r15, %r12
	shrq    $2, %r12
	shlq    $2, %r12
	addq    %rcx, %r12
	movq    %r8, %rax
	imulq   %r15, %rax
	addq    %r12, %rax
	shlq    $3, %rax
	addq    %r13, %rax
	movsd   0(%rax), %xmm4
	movq    %r12, %rax
	shlq    $3, %rax
	addq    %rdi, %rax
	movsd   0(%rax), %xmm5
	vmulsd  %xmm4, %xmm5, %xmm4
	vaddsd  %xmm2, %xmm4, %xmm2
	incl    %rcx
	jmp     .Lstep4_tail_loop

.Lstep4_reduce:
	# Reduce ymm2 (4 doubles) to a single sum
	vextractf128 $1, %ymm2, %xmm3
	vaddpd  %xmm2, %xmm3, %xmm2
	vshufpd $1, %xmm2, %xmm2, %xmm3
	vaddsd  %xmm2, %xmm3, %xmm2   # xmm2 = sum

	# w[i] += alpha * sum
	vmulsd  %xmm0, %xmm2, %xmm2
	movq    %r8, %rax
	shlq    $3, %rax
	addq    %rsi, %rax            # rax = &w[i]
	movsd   0(%rax), %xmm3
	vaddsd  %xmm3, %xmm2, %xmm2
	vmovsd  %xmm2, 0(%rax)

	addq    $1, %r8
	jmp     .Lstep4_row_loop

.Lstep4_done:
	vzeroupper
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret
