    .text
    .globl mm2
    .type   mm2, @function

# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# rdi = ni, rsi = nj, rdx = nk, rcx = nl,
# xmm0 = alpha, xmm1 = beta,
# r8 = tmp, r9 = A, [rbp+16] = B, [rbp+24] = C, [rbp+32] = D
#
# Frame layout (after prologue): the 5 callee-saved pushes occupy
# -8(%rbp) .. -40(%rbp); our scratch area starts at -48(%rbp).

mm2:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $88, %rsp               # scratch: -48(%rbp) .. -128(%rbp)

    # stash incoming args in the frame scratch area
    mov     %rdi, -48(%rbp)         # ni
    mov     %rsi, -56(%rbp)         # nj
    mov     %rdx, -64(%rbp)         # nk
    mov     %rcx, -72(%rbp)         # nl
    mov     %r8,  -80(%rbp)         # tmp
    mov     %r9,  -88(%rbp)         # A
    mov     16(%rbp), %rax          # B
    mov     %rax, -96(%rbp)
    mov     24(%rbp), %rax          # C
    mov     %rax, -104(%rbp)
    mov     32(%rbp), %rax          # D
    mov     %rax, -112(%rbp)

    vbroadcastsd %xmm0, %ymm14      # alpha broadcast
    vmovsd  %xmm1, -120(%rbp)       # save beta (scalar)

# ============================================================
# Phase 1:  tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
#           loop order i, k, j  (j vectorized, unit stride)
# ============================================================

    mov     -48(%rbp), %r15         # i counter = ni
    mov     -80(%rbp), %r12         # tmp row ptr
    mov     -88(%rbp), %r13         # A row ptr

.Lp1_i:
    # ---- zero tmp row: tmp[i][0..nj-1] = 0
    mov     -56(%rbp), %rcx         # nj
    xor     %rax, %rax
    vxorpd  %ymm0, %ymm0, %ymm0
.Lp1_zero4:
    cmp     $4, %rcx
    jl      .Lp1_zero1
    vmovupd %ymm0, (%r12,%rax,8)
    add     $4, %rax
    sub     $4, %rcx
    jmp     .Lp1_zero4
.Lp1_zero1:
    test    %rcx, %rcx
    jle     .Lp1_zero_done
.Lp1_zero1_lp:
    vmovsd  %xmm0, (%r12,%rax,8)
    add     $1, %rax
    sub     $1, %rcx
    jnz     .Lp1_zero1_lp
.Lp1_zero_done:

    # ---- for k = 0 .. nk-1
    mov     -64(%rbp), %r14         # k counter = nk
    mov     -96(%rbp), %rbx         # B row ptr (k-th row of B)
    xor     %r10, %r10              # k index (for A[i][k])

.Lp1_k:
    vbroadcastsd (%r13,%r10,8), %ymm13   # A[i][k]
    vmulpd  %ymm14, %ymm13, %ymm13       # a = alpha * A[i][k]

    mov     -56(%rbp), %rcx         # nj
    xor     %rax, %rax              # j

.Lp1_j16:
    cmp     $16, %rcx
    jl      .Lp1_j4
    vmovupd (%rbx,%rax,8), %ymm0
    vmovupd 32(%rbx,%rax,8), %ymm1
    vmovupd 64(%rbx,%rax,8), %ymm2
    vmovupd 96(%rbx,%rax,8), %ymm3
    vmulpd  %ymm13, %ymm0, %ymm0
    vmulpd  %ymm13, %ymm1, %ymm1
    vmulpd  %ymm13, %ymm2, %ymm2
    vmulpd  %ymm13, %ymm3, %ymm3
    vaddpd  (%r12,%rax,8), %ymm0, %ymm0
    vaddpd  32(%r12,%rax,8), %ymm1, %ymm1
    vaddpd  64(%r12,%rax,8), %ymm2, %ymm2
    vaddpd  96(%r12,%rax,8), %ymm3, %ymm3
    vmovupd %ymm0, (%r12,%rax,8)
    vmovupd %ymm1, 32(%r12,%rax,8)
    vmovupd %ymm2, 64(%r12,%rax,8)
    vmovupd %ymm3, 96(%r12,%rax,8)
    add     $16, %rax
    sub     $16, %rcx
    jmp     .Lp1_j16

.Lp1_j4:
    cmp     $4, %rcx
    jl      .Lp1_j1
    vmovupd (%rbx,%rax,8), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vaddpd  (%r12,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%rax,8)
    add     $4, %rax
    sub     $4, %rcx
    jmp     .Lp1_j4

.Lp1_j1:
    test    %rcx, %rcx
    jle     .Lp1_j_done
.Lp1_j1_lp:
    vmovsd  (%rbx,%rax,8), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vaddsd  (%r12,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r12,%rax,8)
    add     $1, %rax
    sub     $1, %rcx
    jnz     .Lp1_j1_lp
.Lp1_j_done:

    # advance to next row of B
    mov     -56(%rbp), %rax         # nj
    shl     $3, %rax
    add     %rax, %rbx
    add     $1, %r10
    sub     $1, %r14
    jnz     .Lp1_k

    # next i: advance tmp row by nj, A row by nk
    mov     -56(%rbp), %rax
    shl     $3, %rax
    add     %rax, %r12
    mov     -64(%rbp), %rax
    shl     $3, %rax
    add     %rax, %r13
    sub     $1, %r15
    jnz     .Lp1_i

# ============================================================
# Phase 2:  D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
#           loop order i, j  (l vectorized, unit stride)
# ============================================================

    vbroadcastsd -120(%rbp), %ymm14 # beta broadcast

    mov     -48(%rbp), %r15         # i counter = ni
    mov     -80(%rbp), %r12         # tmp row ptr
    mov     -112(%rbp), %r13        # D row ptr

.Lp2_i:
    # ---- D[i][*] *= beta
    mov     -72(%rbp), %rcx         # nl
    xor     %rax, %rax
.Lp2_sc4:
    cmp     $4, %rcx
    jl      .Lp2_sc1
    vmovupd (%r13,%rax,8), %ymm0
    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)
    add     $4, %rax
    sub     $4, %rcx
    jmp     .Lp2_sc4
.Lp2_sc1:
    test    %rcx, %rcx
    jle     .Lp2_sc_done
.Lp2_sc1_lp:
    vmovsd  (%r13,%rax,8), %xmm0
    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)
    add     $1, %rax
    sub     $1, %rcx
    jnz     .Lp2_sc1_lp
.Lp2_sc_done:

    # ---- for j = 0 .. nj-1
    mov     -56(%rbp), %r14         # j counter = nj
    mov     -104(%rbp), %rbx        # C row ptr (j-th row)
    xor     %r10, %r10              # j index

.Lp2_j:
    vbroadcastsd (%r12,%r10,8), %ymm13   # t = tmp[i][j]

    mov     -72(%rbp), %rcx         # nl
    xor     %rax, %rax              # l

.Lp2_l16:
    cmp     $16, %rcx
    jl      .Lp2_l4
    vmovupd (%rbx,%rax,8), %ymm0
    vmovupd 32(%rbx,%rax,8), %ymm1
    vmovupd 64(%rbx,%rax,8), %ymm2
    vmovupd 96(%rbx,%rax,8), %ymm3
    vmulpd  %ymm13, %ymm0, %ymm0
    vmulpd  %ymm13, %ymm1, %ymm1
    vmulpd  %ymm13, %ymm2, %ymm2
    vmulpd  %ymm13, %ymm3, %ymm3
    vaddpd  (%r13,%rax,8), %ymm0, %ymm0
    vaddpd  32(%r13,%rax,8), %ymm1, %ymm1
    vaddpd  64(%r13,%rax,8), %ymm2, %ymm2
    vaddpd  96(%r13,%rax,8), %ymm3, %ymm3
    vmovupd %ymm0, (%r13,%rax,8)
    vmovupd %ymm1, 32(%r13,%rax,8)
    vmovupd %ymm2, 64(%r13,%rax,8)
    vmovupd %ymm3, 96(%r13,%rax,8)
    add     $16, %rax
    sub     $16, %rcx
    jmp     .Lp2_l16

.Lp2_l4:
    cmp     $4, %rcx
    jl      .Lp2_l1
    vmovupd (%rbx,%rax,8), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vaddpd  (%r13,%rax,8), %ymm0, %ymm0
    vmovupd %ymm0, (%r13,%rax,8)
    add     $4, %rax
    sub     $4, %rcx
    jmp     .Lp2_l4

.Lp2_l1:
    test    %rcx, %rcx
    jle     .Lp2_l_done
.Lp2_l1_lp:
    vmovsd  (%rbx,%rax,8), %xmm0
    vmulsd  %xmm13, %xmm0, %xmm0
    vaddsd  (%r13,%rax,8), %xmm0, %xmm0
    vmovsd  %xmm0, (%r13,%rax,8)
    add     $1, %rax
    sub     $1, %rcx
    jnz     .Lp2_l1_lp
.Lp2_l_done:

    # advance to next row of C
    mov     -72(%rbp), %rax         # nl
    shl     $3, %rax
    add     %rax, %rbx
    add     $1, %r10
    sub     $1, %r14
    jnz     .Lp2_j

    # next i: advance tmp row by nj, D row by nl
    mov     -56(%rbp), %rax
    shl     $3, %rax
    add     %rax, %r12
    mov     -72(%rbp), %rax
    shl     $3, %rax
    add     %rax, %r13
    sub     $1, %r15
    jnz     .Lp2_i

    vzeroupper
    lea     -40(%rbp), %rsp         # point at saved r15
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
