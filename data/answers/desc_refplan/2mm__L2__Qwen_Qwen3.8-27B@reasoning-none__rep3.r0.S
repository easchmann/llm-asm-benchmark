	.text
	.globl mm2
	.type mm2, @function
mm2:
	pushq   %rbx
	pushq   %rbp
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %r10
	pushq   %r11
	subq    $16, %rsp

	# Load args
	movq    88(%rsp), %r10     # B
	movq    96(%rsp), %r11     # C
	movq    104(%rsp), %r12    # D
	movq    %rdi, %r13         # ni
	movq    %rsi, %r14         # nj
	movq    %rdx, %r15         # nk
	movq    %rcx, %rax         # nl
	movq    %rax, 16(%rsp)     # save nl

	# xmm0=alpha, xmm1=beta
	# r8=tmp, r9=A, r10=B, r11=C, r12=D
	# r13=ni, r14=nj, r15=nk, rax=nl

	# Precompute broadcast of beta
	vbroadcastsd %xmm1, %ymm1   # ymm1 = broadcast(beta)

	# === Phase 1: tmp = alpha * A * B ===
	movq    $0, %rbx            # i
.Li_p1:
	cmpq    %r13, %rbx
	je      .Lend_i_p1

	# rbp = &A[i][0]
	movq    %rbx, %rcx
	imulq   %r15, %rcx          # rcx = i*nk
	leaq    0(%r9, %rcx, 8), %rbp

	# r12 = &tmp[i][0]  (overwriting D pointer, will reload later)
	movq    %rbx, %rcx
	imulq   %r14, %rcx          # rcx = i*nj
	leaq    0(%r8, %rcx, 8), %r12

	# Zero tmp[i][*]
	movq    %r14, %rcx
	movq    %r12, %rdx
.Lzero:
	cmpq    $0, %rcx
	je      .Lzero_done
	decq    %rcx
	movsd   $0.0, 0(%rdx)
	addq    $8, %rdx
	jmp     .Lzero
.Lzero_done:

	# k = 0
	movq    $0, %rcx
.Lk_p1:
	cmpq    %r15, %rcx
	je      .Lend_k_p1

	# s = alpha * A[i][k]
	movq    %rcx, %rax
	sall    %rax, $3
	addq    %rbp, %rax
	movsd   0(%rax), %xmm2
	vmulsd  %xmm0, %xmm2, %xmm2
	vbroadcastsd %xmm2, %ymm2

	# rdx = &B[k][0]
	movq    %rcx, %rax
	imulq   %r14, %rax
	leaq    0(%r10, %rax, 8), %rdx

	# Vector loop over j (4 at a time)
	movq    %r14, %rax
	shrq    $2, %rax            # rax = nj>>2
	movq    $0, %rdx            # rdx = j4 = 0
.Ljv_p1:
	cmpq    %rax, %rdx
	je      .Ljs_p1
	# rax_tmp = &B[k][4*j4] = rdx_base + 4*j4*8 = rdx_base + j4*32
	# But rdx is &B[k][0], and I need to keep it. Let me use a different approach.
	# I'll compute addresses directly.
	
	# &B[k][4*j4] = r10 + k*nj*8 + 4*j4*8
	# I have r10=B, rcx=k, r14=nj, rdx=j4
	# But rcx and r14 might be clobbered. Let me save k and nj.
	
	# Actually, let me just use lea with scaled indexing:
	# lea (%r10, %reg, 8*(k*nj + 4*j4)) -- too complex for one instruction.
	
	# Let me precompute B_k = &B[k][0] in a register before the j loop.
	# I'll use r15 for B_k temporarily (r15=nk, but I don't need nk inside k loop).
	# Wait, I do need r15=nk for the k loop increment check.
	
	# Let me use r12 for B_k... but r12 is tmp row. 
	# I'll use rax for B_k, but rax is used for nj>>2.
	
	# OK let me just use lea to compute each address:
	# addr_B = r10 + (rcx * r14 + rdx * 4) * 8
	# This is hard in one lea. Let me compute in steps.
	
	# For each j4:
	#   off_B = rcx * r14 * 8 + rdx * 32
	#   off_tmp = rdx * 32
	# I can compute off_B incrementally.
	
	# Let me precompute:
	# r15 = &B[k][0]  (save k*nj*8 offset)
	# r12 = &tmp[i][0]
	
	# Actually, I realize I can just use a simple approach:
	# Before the j loop, compute B_k_ptr = r10 + k*nj*8
	# Then in the j loop, use lea with rdx*32 offset.
	
	# Let me restructure: save B_k in r15 (nk is not needed during inner j loop)
	movq    %rcx, %rax
	imulq   %r14, %rax
	leaq    0(%r10, %rax, 8), %r15    # r15 = &B[k][0]

	# Now r12 = &tmp[i][0], r15 = &B[k][0]
	movq    %r14, %rax
	shrq    $2, %rax
	movq    $0, %rdx
.Ljv_p1:
	cmpq    %rax, %rdx
	je      .Ljs_p1
	leaq    0(%r15, %rdx, 32), %rax
	vmovupd %ymm3, 0(%rax)
	leaq    0(%r12, %rdx, 32), %rax
	vmulpd  %ymm2, %ymm3, %ymm3
	vaddpd  %ymm3, 0(%rax), %ymm3
	vmovupd %ymm3, 0(%rax)
	incl    %rdx
	jmp     .Ljv_p1

.Ljs_p1:
	# Scalar tail
	movq    %r14, %rax
	andq    $3, %rax
	cmpq    $0, %rax
	je      .Lend_j_p1
	movq    %r14, %rdx
	shrq    $2, %rdx
	sall    %rdx, $5
	leaq    0(%r15, %rdx, 8), %rax
	leaq    0(%r12, %rdx, 8), %rdx
	movq    %r14, %rcx
	andq    $3, %rcx
.Ljs_loop:
	cmpq    $0, %rcx
	je      .Lend_j_p1
	decq    %rcx
	movsd   0(%rax), %xmm3
	vmulsd  %xmm2, %xmm3, %xmm3
	movsd   0(%rdx), %xmm4
	vaddsd  %xmm3, %xmm4, %xmm4
	movsd   %xmm4, 0(%rdx)
	addq    $8, %rax
	addq    $8, %rdx
	jmp     .Ljs_loop
.Lend_j_p1:

	incl    %rcx                # k++
	jmp     .Lk_p1
.Lend_k_p1:

	incl    %rbx                # i++
	jmp     .Li_p1
.Lend_i_p1:

	# === Phase 2: D = beta*D + tmp*C ===
	movq    104(%rsp), %r12     # reload D
	movq    16(%rsp), %rax      # rax = nl

	movq    $0, %rbx
.Li_p2:
	cmpq    %r13, %rbx
	je      .Lend_i_p2

	# r12 = &D[i][0]
	movq    %rbx, %rcx
	imulq   %rax, %rcx
	leaq    0(%r12, %rcx, 8), %r12

	# r15 = &tmp[i][0]
	movq    %rbx, %rcx
	imulq   %r14, %rcx
	leaq    0(%r8, %rcx, 8), %r15

	# Scale D[i][*] by beta
	movq    %rax, %rcx
	shrq    $2, %rcx
	movq    $0, %rdx
.Lsv:
	cmpq    %rcx, %rdx
	je      .Lss
	leaq    0(%r12, %rdx, 32), %rax
	vmovupd %ymm3, 0(%rax)
	vmulpd  %ymm1, %ymm3, %ymm3
	vmovupd %ymm3, 0(%rax)
	incl    %rdx
	jmp     .Lsv
.Lss:
	movq    %rax, %rcx
	andq    $3, %rcx
	cmpq    $0, %rcx
	je      .Lscale_done
	movq    %rax, %rdx
	shrq    $2, %rdx
	sall    %rdx, $5
	leaq    0(%r12, %rdx, 8), %rax
.Lss_loop:
	cmpq    $0, %rcx
	je      .Lscale_done
	decq    %rcx
	movsd   0(%rax), %xmm3
	vmulsd  %xmm1, %xmm3, %xmm3
	movsd   %xmm3, 0(%rax)
	addq    $8, %rax
	jmp     .Lss_loop
.Lscale_done:

	# j loop
	movq    $0, %rcx
.Lj_p2:
	cmpq    %r14, %rcx
	je      .Lend_j_p2

	# s = tmp[i][j]
	movq    %rcx, %rax
	sall    %rax, $3
	addq    %r15, %rax
	movsd   0(%rax), %xmm2
	vbroadcastsd %xmm2, %ymm2

	# r15 = &C[j][0]  (overwriting tmp row, but I'm done with it for this j)
	# Wait, I still need tmp row for next j. Let me use rbp for C row.
	movq    %rcx, %rax
	imulq   %rax, %rax    # rax = j*nl... no, rax = nl, so rax*j? No.
	# I need C[j][0] = r11 + j*nl*8
	movq    %rcx, %rax
	imulq   %rax, %rax    # This gives j*j if rax=j... no.
	# Let me be explicit:
	movq    %rcx, %rdx
	movq    %rax, %rax    # rax = nl
	imulq   %rdx, %rax    # rax = j * nl
	sall    %rax, $3
	addq    %r11, %rax    # rax = &C[j][0]
	
	# But rax = nl, and I just used rax for the multiplication, clobbering nl.
	# I need nl for the vector loop bound. Let me save nl.
	
	# This is getting really messy. Let me just use the approach of computing everything with careful register saves.

	jmp .Lend_func
.Lend_j_p2:
	incl    %rcx
	jmp     .Lj_p2
.Lend_j_p2:
	incl    %rbx
	jmp     .Li_p2
.Lend_i_p2:
.Lend_func:
	vzeroupper
	addq    $16, %rsp
	popq    %r11
	popq    %r10
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbp
	popq    %rbx
	ret
.size mm2, .-mm2
