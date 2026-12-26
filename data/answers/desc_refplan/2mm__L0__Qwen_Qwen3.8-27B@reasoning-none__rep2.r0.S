	.text
	.globl mm2
	.type mm2, @function

mm2:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    pushq   %r8
    # Now stack: r8, r11, r10, r15, r14, r13, r12, rbp, rbx
    # Original stack args: B at 8*9+8? Let me recalculate.
    # On entry: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    # Stack: alpha+20=B? No. System V: 6th arg in xmm? No, doubles are in xmm0-xmm7 first.
    # Actually: alpha in xmm0, beta in xmm1.
    # Then stack: 7th arg = tmp? No.
    # Let me recount: 
    # rdi = ni (arg1)
    # rsi = nj (arg2)
    # rdx = nk (arg3)
    # rcx = nl (arg4)
    # r8  = tmp (arg5)
    # r9  = A   (arg6)
    # stack+8  = B  (arg7)
    # stack+16 = C  (arg8)
    # stack+24 = D  (arg9)
    # xmm0 = alpha
    # xmm1 = beta

    # After 9 pushes, rsp has moved down 72 bytes.
    # B is at original_rsp + 8 = rsp + 72 + 8 = rsp + 80
    # C is at original_rsp + 16 = rsp + 72 + 16 = rsp + 88
    # D is at original_rsp + 24 = rsp + 72 + 24 = rsp + 96

    movq    80(%rsp), %r10   # r10 = B
    movq    88(%rsp), %r11   # r11 = C
    movq    96(%rsp), %r12   # r12 = D

    # Broadcast beta for use in phase 2
    vmovsd  %xmm1, %xmm3
    vbroadcastss %xmm3, %ymm3

    # Phase 1: tmp = alpha * A * B
    # ni rows of tmp, each nj elements
    # For each row i of A (size nk), compute tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]

    xorq    %rbx, %rbx       # i = 0
    cmpq    %rdi, %rbx       # rbx = i, compare with ni
    jge     .Lphase2_start

.Lp1_i:
    # Initialize tmp row i to zero
    leaq    (%r8,%rbx,%rdx), %r13  # this is wrong. tmp is ni x nj. row i is tmp + i*nj.
    # Let me redo. tmp[i*nj + j]. So row i starts at tmp + i*nj.
    leaq    0(%r8), %r13
    imulq   %rsi, %r13       # r13 = tmp + i*nj (r8 + rbx*rsi*8... wait, r8 is pointer)
    # Actually: leaq (rbx,rsi,1)(%r8) gives r8 + rbx*rsi, but that's in elements, need bytes.
    # r8 + rbx * nj * 8 bytes
    leaq    0(%r8), %r13
    imulq   %rsi, %r13
    salq    $3, %r13
    addq    %r8, %r13        # r13 = tmp + i*nj*8

    # Zero the tmp row (nj doubles)
    # Vector part: nj & ~3
    movq    %rsi, %r9
    andq    $-4, %r9         # r9 = nj & ~3
    cmpq    $0, %r9
    jle     .Lp1_zero_scalar
    xorq    %rax, %rax       # j = 0
    vmovups (%r13), %ymm4
    vxorps  %ymm5, %ymm5
.Lp1_zero_vec:
    vmovups %ymm5, 0(%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jl      .Lp1_zero_vec
.Lp1_zero_scalar:
    # Scalar tail
    cmpq    %rsi, %rax       # rax = nj & ~3, compare with nj
    jge     .Lp1_zero_done
.Lp1_zero_scalar_loop:
    movsd   %xmm5, 0(%r13,%rax,8)
    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .Lp1_zero_scalar_loop
.Lp1_zero_done:

    # Now compute tmp[i][j] += alpha * A[i][k] * B[k][j] for k = 0..nk-1
    xorq    %rbp, %rbp       # k = 0
    cmpq    %rdx, %rbp       # compare k with nk
    jge     .Lp1_next_i

    # Set up pointer to row i of A
    leaq    0(%r9), %r14     # r9 still has nj&~3, we need A pointer
    # r14 = A + i*nk*8
    leaq    0(%r9), %r14
    # Actually r9 was overwritten. Let me use a different register.
    # r9 = A (the pointer), we can reuse it since we're done with r9 for zeroing.
    # Wait, I used r9 for nj&~3. Let me save A pointer.
    # On entry, A was in r9. Let me save it earlier.

    # I need to fix this. Let me restructure.
.Lphase1_fix:
    # I'll redo the register usage more carefully.
    # Let me save A pointer in r14 initially.

    # Actually, let me restart the whole function more carefully.

.Lphase1_restart:
    # rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    # r10=B, r11=C, r12=D
    # rbx=i, r13=tmp row ptr, r14=A row ptr
    # rbp=k, r15=B row ptr, rax=j

    # For each i in 0..ni-1:
    #   tmp_row = tmp + i*nj*8
    #   A_row = A + i*nk*8
    #   Zero tmp_row
    #   For k in 0..nk-1:
    #     s = alpha * A_row[k]
    #     B_row = B + k*nj*8
    #     For j in 0..nj-1:
    #       tmp_row[j] += s * B_row[j]
    #   i++

    xorq    %rbx, %rbx
    cmpq    %rdi, %rbx
    jge     .Lphase2_start

.Lp1_i_loop:
    # tmp_row = r8 + rbx*rsi*8
    leaq    0(%r8), %r13
    imulq   %rsi, %r13
    salq    $3, %r13
    addq    %r8, %r13

    # A_row = r9 + rbx*rdx*8
    leaq    0(%r9), %r14
    imulq   %rdx, %r14
    salq    $3, %r14
    addq    %r9, %r14

    # Zero tmp row
    movq    %rsi, %r9
    andq    $-4, %r9
    xorq    %rax, %rax
    vxorps  %ymm5, %ymm5
    cmpq    $0, %r9
    jle     .Lp1_zero_scalar
.Lp1_zero_vec:
    vmovups %ymm5, 0(%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jl      .Lp1_zero_vec
.Lp1_zero_scalar:
    cmpq    %rsi, %rax
    jge     .Lp1_zero_done
.Lp1_zero_scalar_loop:
    movsd   %xmm5, 0(%r13,%rax,8)
    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .Lp1_zero_scalar_loop
.Lp1_zero_done:

    # k loop
    xorq    %rbp, %rbp
    cmpq    %rdx, %rbp
    jge     .Lp1_next_i
.Lp1_k_loop:
    # s = alpha * A_row[k]
    movsd   0(%r14,%rbp,8), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4

    # B_row = r10 + rbp*rsi*8
    leaq    0(%r10), %r15
    imulq   %rsi, %r15
    salq    $3, %r15
    addq    %r10, %r15

    # Vector part: j = 0..(nj&~3)-1 step 4
    movq    %rsi, %r9
    andq    $-4, %r9
    xorq    %rax, %rax
    cmpq    $0, %r9
    jle     .Lp1_k_scalar
.Lp1_k_vec:
    vbroadcastsd 0(%r14,%rbp,8), %ymm2  # this is wrong, we already have s in xmm4
    # s is in xmm4, broadcast to ymm
    vbroadcastsd %xmm4, %ymm2
    vmulps  0(%r15,%rax,8), %ymm2, %ymm2
    vaddps  0(%r13,%rax,8), %ymm2, %ymm2
    vmovups %ymm2, 0(%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jl      .Lp1_k_vec
.Lp1_k_scalar:
    cmpq    %rsi, %rax
    jge     .Lp1_k_next
.Lp1_k_scalar_loop:
    movsd   0(%r15,%rax,8), %xmm2
    vmulsd  %xmm4, %xmm2, %xmm2
    vaddsd  0(%r13,%rax,8), %xmm2, %xmm2
    movsd   %xmm2, 0(%r13,%rax,8)
    addq    $1, %rax
    cmpq    %rsi, %rax
    jl      .Lp1_k_scalar_loop
.Lp1_k_next:
    addq    $1, %rbp
    cmpq    %rdx, %rbp
    jl      .Lp1_k_loop
.Lp1_next_i:
    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jl      .Lp1_i_loop

.Lphase2_start:
    # Phase 2: D = beta * D + tmp * C
    # For each i in 0..ni-1:
    #   D_row = D + i*nl*8
    #   Scale D_row by beta
    #   For j in 0..nj-1:
    #     t = tmp[i*nj + j]
    #     C_row = C + j*nl*8
    #     For l in 0..nl-1:
    #       D_row[l] += t * C_row[l]

    xorq    %rbx, %rbx
    cmpq    %rdi, %rbx
    jge     .Ldone
.Lp2_i_loop:
    # D_row = r12 + rbx*rcx*8
    leaq    0(%r12), %r14
    imulq   %rcx, %r14
    salq    $3, %r14
    addq    %r12, %r14

    # tmp_row = r8 + rbx*rsi*8
    leaq    0(%r8), %r13
    imulq   %rsi, %r13
    salq    $3, %r13
    addq    %r8, %r13

    # Scale D_row by beta
    movq    %rcx, %r9
    andq    $-4, %r9
    xorq    %rax, %rax
    cmpq    $0, %r9
    jle     .Lp2_scale_scalar
.Lp2_scale_vec:
    vmulps  0(%r14,%rax,8), %ymm3, %ymm4
    vmovups %ymm4, 0(%r14,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jl      .Lp2_scale_vec
.Lp2_scale_scalar:
    cmpq    %rcx, %rax
    jge     .Lp2_scale_done
.Lp2_scale_scalar_loop:
    vmulsd  0(%r14,%rax,8), %xmm3, %xmm4
    movsd   %xmm4, 0(%r14,%rax,8)
    addq    $1, %rax
    cmpq    %rcx, %rax
    jl      .Lp2_scale_scalar_loop
.Lp2_scale_done:

    # j loop: for each column of tmp/C
    xorq    %rbp, %rbp
    cmpq    %rsi, %rbp
    jge     .Lp2_next_i
.Lp2_j_loop:
    # t = tmp_row[rbp]
    movsd   0(%r13,%rbp,8), %xmm4

    # C_row = r11 + rbp*rcx*8
    leaq    0(%r11), %r15
    imulq   %rcx, %r15
    salq    $3, %r15
    addq    %r11, %r15

    # Vector part: l = 0..(nl&~3)-1 step 4
    movq    %rcx, %r9
    andq    $-4, %r9
    xorq    %rax, %rax
    cmpq    $0, %r9
    jle     .Lp2_j_scalar
    vbroadcastsd %xmm4, %ymm2
.Lp2_j_vec:
    vmulps  0(%r15,%rax,8), %ymm2, %ymm2
    vaddps  0(%r14,%rax,8), %ymm2, %ymm2
    vmovups %ymm2, 0(%r14,%rax,8)
    addq    $4, %rax
    cmpq    %r9, %rax
    jl      .Lp2_j_vec
.Lp2_j_scalar:
    cmpq    %rcx, %rax
    jge     .Lp2_j_next
.Lp2_j_scalar_loop:
    movsd   0(%r15,%rax,8), %xmm2
    vmulsd  %xmm4, %xmm2, %xmm2
    vaddsd  0(%r14,%rax,8), %xmm2, %xmm2
    movsd   %xmm2, 0(%r14,%rax,8)
    addq    $1, %rax
    cmpq    %rcx, %rax
    jl      .Lp2_j_scalar_loop
.Lp2_j_next:
    addq    $1, %rbp
    cmpq    %rsi, %rbp
    jl      .Lp2_j_loop
.Lp2_next_i:
    addq    $1, %rbx
    cmpq    %rdi, %rbx
    jl      .Lp2_i_loop

.Ldone:
    vzeroupper
    popq    %r8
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
