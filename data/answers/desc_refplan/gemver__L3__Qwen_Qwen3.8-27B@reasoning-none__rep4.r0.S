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
	movq    %r9,    %r10    # v2 (r10 is caller-saved, fine for us)
	
	# Load w, x, y, z from stack (original rsp + 40 now)
	movq    48(%rsp), %r11  # w
	movq    56(%rsp), %r10  # wait, r10 is used. Let me use different regs.
	
	# Let me reassign:
	# r15 = n
	# r13 = A
	# r14 = u1
	# rbx = v1
	# r12 = u2
	# r10 = v2
	# Need: w, x, y, z in registers
	# Available: r11, rax, rcx, rdi, rsi, rdx, r8, r9 (caller-saved)
	
	movq    48(%rsp), %r11  # w
	movq    56(%rsp), %rax  # x
	movq    64(%rsp), %rcx  # y
	movq    72(%rsp), %rdx  # z

	# xmm0 = alpha, xmm1 = beta (preserved)

	# ===== Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] for all i,j =====
	movq    $0, %r14    # will use r14 as row index, but r14=u1. Let me use rax for indices.
	
	# I'm getting confused with register reuse. Let me use a clear scheme:
	# r15 = n
	# r13 = A base
	# r12 = u2 base (was u2, but I stored u2 in r12)
	# r14 = u1 base
	# rbx = v1 base
	# r10 = v2 base
	# r11 = w
	# rax = x
	# rcx = y
	# rdx = z
	# r8, r9, rsi, rdi are free for temporaries
	# rdi was n, now free since n is in r15

	movq    $0, %r8     # r8 = row index i
	movq    %r15, %r9   # r9 = n (for comparison)

.Lstep1_row_loop:
	cmpq    %r9, %r8
	jge     .Lstep1_done

	# i = r8
	movq    %r8, %r12   # temp for i
	# Load u1[i] and u2[i]
	movsd   0(,%r14,8), %xmm2
	movsd   0(,%r12,8), %xmm3
	vbroadcastsd %xmm2, %ymm4    # ymm4 = u1[i] broadcast
	vbroadcastsd %xmm3, %ymm5    # ymm5 = u2[i] broadcast

	# Compute &A[i][0]
	movq    %r8, %rax
	imulq   %r15, %rax
	shlq    $3, %rax
	addq    %r13, %rax          # rax = &A[i][0]

	# Process n columns
	movq    %r15, %rcx          # rcx = j counter (will use for tail)
	movq    %r15, %r9           # r9 = n
	shrq    $2, %r9             # r9 = n/4 vectors
	movq    $0, %rcx            # rcx = 0 (vector loop counter)
	movq    %rax, %r10          # r10 = current pointer in A row (but r10=v2! conflict)
	
	# r10 conflicts with v2. Let me use rsi for A row pointer.
	movq    %rax, %rsi          # rsi = &A[i][0]

.Lstep1_vec_loop:
	cmpq    %r9, %rcx
	jge     .Lstep1_tail

	# Load 4 doubles from v1 and v2
	movq    %rcx, %rax
	shlq    $2, %rax            # rax = j*4
	leaq    0(,%rbx,8), %rdx    # rdx = &v1[j*4] ... but rdx=z! 
	# Conflict again. Let me be more careful.

	# I'll use: r12 for temp j*4, and compute addresses with lea
	movq    %rcx, %r12
	shlq    $2, %r12            # r12 = j*4
	leaq    0(,%r12,8), %rax    # rax = j*4*8 = byte offset
	addq    %rbx, %rax          # rax = &v1[j*4]
	vmovupd 0(%rax), %ymm6       # ymm6 = v1[j*4..j*4+3]
	
	leaq    0(,%r12,8), %rax    # rax = j*4*8
	addq    %r10, %rax          # rax = &v2[j*4]
	vmovupd 0(%rax), %ymm7       # ymm7 = v2[j*4..j*4+3]

	# A[i][j*4..] += u1[i]*v1[j*4..] + u2[i]*v2[j*4..]
	vmulpd  %ymm4, %ymm6, %ymm6  # ymm6 = u1[i] * v1[j*4..]
	vmulpd  %ymm5, %ymm7, %ymm7  # ymm7 = u2[i] * v2[j*4..]
	vaddpd  %ymm6, %ymm7, %ymm6  # ymm6 = sum
	vmovupd 0(%rsi), %ymm2
	vaddpd  %ymm2, %ymm6, %ymm2
	vmovupd %ymm2, 0(%rsi)

	addq    $4, %rsi
	incl    %rcx
	jmp     .Lstep1_vec_loop

.Lstep1_tail:
	# Handle remaining n%4 columns
	movq    %r15, %rax
	andq    $3, %rax            # rax = n%4
	movq    $0, %rcx            # rcx = tail index
	cmpq    $0, %rax
	je      .Lstep1_next_row

.Lstep1_tail_loop:
	cmpq    %rax, %rcx
	jge     .Lstep1_next_row

	# j = (n/4)*4 + rcx
	movq    %r15, %r12
	shrq    $2, %r12
	shlq    $2, %r12            # r12 = (n/4)*4
	addq    %rcx, %r12          # r12 = j
	shlq    $3, %r12            # r12 = j*8

	# A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ymm4 = u1[i] (low), ymm5 = u2[i] (low)
	# Extract scalar or just do scalar
	movq    %r12, %rax
	addq    %rbx, %rax          # &v1[j]
	movsd   0(%rax), %ymm6
	vmulsd  %ymm4, %ymm6, %ymm6  # u1[i]*v1[j] in low

	movq    %r12, %rax
	addq    %r10, %rax          # &v2[j]
	movsd   0(%rax), %ymm7
	vmulsd  %ymm5, %ymm7, %ymm7  # u2[i]*v2[j] in low

	vaddsd  %ymm6, %ymm7, %ymm6

	addq    %r13, %rsi          # wait, rsi already advanced. Let me recompute.
	# rsi was advanced by (n/4)*4*8 bytes in vector loop
	# But I need &A[i][j] where j=(n/4)*4+rcx
	# rsi currently points to &A[i][(n/4)*4]
	addq    %r12, %rsi          # r12 = j*8... wait r12 was j*8
	# Actually rsi = &A[i][0] + (n/4)*4*8 = &A[i][(n/4)*4]
	# And I want &A[i][(n/4)*4 + rcx] = rsi + rcx*8
	# Let me redo:
	# rsi after vector loop = &A[i][0] + (n/4)*32 = &A[i][(n/4)*4]
	# j = (n/4)*4 + rcx
	# &A[i][j] = rsi + rcx*8

	movq    %rcx, %rax
	shlq    $3, %rax
	addq    %rsi, %rax          # rax = &A[i][j]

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
	# Equivalent: for each i, t = beta*y[i]; x[c] += t*A[i][c] for all c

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
	movq    %rax, %rsi

.Lstep2_vec_loop:
	cmpq    %r9, %rcx
	jge     .Lstep2_tail

	# Load 4 elements from A[i][rcx*4..]
	leaq    0(,%rcx,32), %rax   # rax = rcx*32
	addq    %rsi, %rax
	vmovupd 0(%rax), %ymm6

	# x[rcx*4..] += ymm4 * A[i][rcx*4..]
	vmulpd  %ymm4, %ymm6, %ymm6
	leaq    0(,%rcx,32), %rax
	addq    %rax, %rax          # wait, need x pointer
	# x is in rax? No, rax is clobbered. Let me save x pointer.
	# x was in rax, but I clobbered it. Let me reload.
	movq    56(%rsp), %rax      # reload x
	leaq    0(,%rcx,32), %rdx   # rdx = rcx*32
	addq    %rax, %rdx
	vmovupd 0(%rdx), %ymm2
	vaddpd  %ymm6, %ymm2, %ymm2
	vmovupd %ymm2, 0(%rdx)

	incl    %rcx
	jmp     .Lstep2_vec_loop

.Lstep2_tail:
	movq    %r15, %rax
	andq    $3, %rax            # rax = n%4
	movq    $0, %rcx
	cmpq    $0, %rax
	je      .Lstep2_next_row

.Lstep2_tail_loop:
	cmpq    %rax, %rcx
	jge     .Lstep2_next_row

	movq    %r15, %r12
	shrq    $2, %r12
	shlq    $2, %r12
	addq    %rcx, %r12          # r12 = j
	shlq    $3, %r12

	# A[i][j]
	addq    %r13, %r12
	# Wait, r12 = j*8, need &A[i][j] = A + (i*n+j)*8
	movq    %r8, %r12
	imulq   %r15, %r12
	# I lost j. Let me recompute.
	# j = (n/4)*4 + rcx
	movq    %r15, %r12
	shrq    $2, %r12
	shlq    $2, %r12
	addq    %rcx, %r12          # r12 = j
	movq    %r8, %rax
	imulq   %r15, %rax
	addq    %r12, %rax
	shlq    $3, %rax
	addq    %r13, %rax          # rax = &A[i][j]
	movsd   0(%rax), %ymm6

	# x[j] += beta*y[i]*A[i][j]
	movq    %r12, %rax
	shlq    $3, %rax
	addq    56(%rsp), %rax      # rax = &x[j]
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

.Lstep3_vec_loop:
	cmpq    %r9, %rcx
	jge     .Lstep3_tail
	leaq    0(,%rcx,32), %rax
	addq    72(%rsp), %rax      # &z[rcx*4]
	vmovupd 0(%rax), %ymm2
	leaq    0(,%rcx,32), %rax
	addq    56(%rsp), %rax      # &x[rcx*4]
	vmovupd 0(%rax), %ymm6
	vaddpd  %ymm2, %ymm6, %ymm6
	vmovupd %ymm6, 0(%rax)
	incl    %rcx
	jmp     .Lstep3_vec_loop

.Lstep3_tail:
	movq    %r15, %rax
	andq    $3, %rax
	movq    $0, %rcx
	cmpq    $0, %rax
	je      .Lstep3_done
.Lstep3_tail_loop:
	cmpq    %rax, %rcx
	jge     .Lstep3_done
	movq    %r15, %r12
	shrq    $2, %r12
	shlq    $2, %r12
	addq    %rcx, %r12
	shlq    $3, %r12
	addq    72(%rsp), %r12      # &z[j]
	movsd   0(%r12), %xmm2
	movq    %r12, %rax
	subq    72(%rsp), %rax
	addq    56(%rsp), %rax      # &x[j]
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

.Lstep4_row_loop:
	cmpq    %r9, %r8
	jge     .Lstep4_done

	# i = r8
	movq    %r8, %rax
	imulq   %r15, %rax
	shlq    $3, %rax
	addq    %r13, %rax
	movq    %rax, %rsi          # rsi = &A[i][0]

	# Compute dot product of A[i][0..n-1] with x[0..n-1]
	# Vectorized: accumulate in ymm registers
	vpxor   %ymm2, %ymm2, %ymm2   # ymm2 = 0 (accumulator)
	vpxor   %ymm3, %ymm3, %ymm3   # ymm3 = 0

	movq    %r15, %r9
	shrq    $2, %r9
	movq    $0, %rcx

.Lstep4_vec_loop:
	cmpq    %r9, %rcx
	jge     .Lstep4_tail
	leaq    0(,%rcx,32), %rax
	addq    %rsi, %rax
	vmovupd 0(%rax), %ymm4       # A[i][rcx*4..]
	leaq    0(,%rcx,32), %rax
	addq    56(%rsp), %rax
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
	movq    $0, %rcx
.Lstep4_tail_loop:
	cmpq    %rax, %rcx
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
	addq    56(%rsp), %rax
	movsd   0(%rax), %xmm5
	vmulsd  %xmm4, %xmm5, %xmm4
	vaddsd  %xmm2, %xmm4, %xmm2
	incl    %rcx
	jmp     .Lstep4_tail_loop

.Lstep4_reduce:
	# Reduce ymm2 (4 doubles) to a single sum
	# Add pairs: [0]+[1], [2]+[3], then [0]+[1]
	# Use shuffle to add high 128 to low 128
	vextractf128 $1, %ymm2, %xmm3
	vaddpd  %xmm2, %xmm3, %xmm2
	# Now xmm2 has [a0+a2, a1+a3, -, -]
	# Shuffle to get [a1+a3, a0+a2]
	vshufpd $1, %xmm2, %xmm2, %xmm3
	vaddsd  %xmm2, %xmm3, %xmm2   # xmm2 = sum

	# w[i] += alpha * sum
	vmulsd  %xmm0, %xmm2, %xmm2
	movq    %r8, %rax
	shlq    $3, %rax
	addq    48(%rsp), %rax        # &w[i]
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
