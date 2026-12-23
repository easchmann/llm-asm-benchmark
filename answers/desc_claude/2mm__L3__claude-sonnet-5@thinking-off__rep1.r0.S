# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta, r8=tmp, r9=A
# stack: 8(orig_rsp)=B, 16(orig_rsp)=C, 24(orig_rsp)=D
#
# tmp = alpha * (A*B)      [ni x nj]
# D   = beta*D + tmp*C     [ni x nl]

    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # 6 pushes = 48 bytes. Original B,C,D were at 8,16,24 from original rsp.
    movq    48+8(%rsp), %r13     # B
    movq    48+16(%rsp), %r14    # C
    movq    48+24(%rsp), %r15    # D

    subq    $48, %rsp
    movsd   %xmm0, 0(%rsp)       # alpha
    movsd   %xmm1, 8(%rsp)       # beta
    movq    %rdi, 16(%rsp)       # ni
    movq    %rsi, 24(%rsp)       # nj
    movq    %rdx, 32(%rsp)       # nk
    movq    %rcx, 40(%rsp)       # nl

    movq    %r8, %rbx            # tmp
    movq    %r9, %r12            # A

    # ================= Phase 1: tmp = alpha * (A*B) =================
    xorq    %rsi, %rsi               # i = 0
.p1_i_loop:
    cmpq    16(%rsp), %rsi
    jge     .p1_i_end

    movq    %rsi, %rax
    imulq   24(%rsp), %rax
    leaq    (%rbx,%rax,8), %r9       # r9 = tmp row i

    # zero row i of tmp (nj doubles)
    xorq    %rdi, %rdi
.p1_zero_loop:
    movq    24(%rsp), %rax
    subq    %rdi, %rax
    cmpq    $4, %rax
    jl      .p1_zero_tail
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rdi,8)
    addq    $4, %rdi
    jmp     .p1_zero_loop
.p1_zero_tail:
    cmpq    24(%rsp), %rdi
    jge     .p1_zero_done
    movq    $0, (%r9,%rdi,8)
    incq    %rdi
    jmp     .p1_zero_tail
.p1_zero_done:

    movq    %rsi, %rax
    imulq   32(%rsp), %rax
    leaq    (%r12,%rax,8), %r10      # r10 = A row i

    xorq    %rdi, %rdi               # k = 0
.p1_k_loop:
    cmpq    32(%rsp), %rdi
    jge     .p1_k_end

    movsd   (%r10,%rdi,8), %xmm2     # A[i][k]
    mulsd   0(%rsp), %xmm2           # * alpha
    vbroadcastsd %xmm2, %ymm2

    movq    %rdi, %rax
    imulq   24(%rsp), %rax
    leaq    (%r13,%rax,8), %r11      # r11 = B row k

    xorq    %rcx, %rcx               # j = 0
.p1_j_loop:
    movq    24(%rsp), %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .p1_j_tail
    vmovupd (%r11,%rcx,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%r9,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r9,%rcx,8)
    addq    $4, %rcx
    jmp     .p1_j_loop
.p1_j_tail:
    cmpq    24(%rsp), %rcx
    jge     .p1_j_done
    movsd   (%r11,%rcx,8), %xmm1
    mulsd   %xmm2, %xmm1
    addsd   (%r9,%rcx,8), %xmm1
    movsd   %xmm1, (%r9,%rcx,8)
    incq    %rcx
    jmp     .p1_j_tail
.p1_j_done:
    incq    %rdi
    jmp     .p1_k_loop
.p1_k_end:
    incq    %rsi
    jmp     .p1_i_loop
.p1_i_end:

    # ================= Phase 2: D = beta*D + tmp*C =================
    # D is ni x nl, tmp is ni x nj, C is nj x nl
    # for i in 0..ni-1:
    #   for l in 0..nl-1: D[i*nl+l] *= beta
    #   for j in 0..nj-1:
    #     t = tmp[i*nj+j]
    #     for l in 0..nl-1: D[i*nl+l] += t * C[j*nl+l]

    movsd   8(%rsp), %xmm3            # beta scalar
    vbroadcastsd %xmm3, %ymm3         # beta broadcast

    xorq    %rsi, %rsi                # i = 0
.p2_i_loop:
    cmpq    16(%rsp), %rsi
    jge     .p2_i_end

    movq    %rsi, %rax
    imulq   40(%rsp), %rax
    leaq    (%r15,%rax,8), %r9        # r9 = D row i

    # scale D row by beta
    xorq    %rdi, %rdi
.p2_scale_loop:
    movq    40(%rsp), %rax
    subq    %rdi, %rax
    cmpq    $4, %rax
    jl      .p2_scale_tail
    vmovupd (%r9,%rdi,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%r9,%rdi,8)
    addq    $4, %rdi
    jmp     .p2_scale_loop
.p2_scale_tail:
    cmpq    40(%rsp), %rdi
    jge     .p2_scale_done
    movsd   (%r9,%rdi,8), %xmm1
    mulsd   %xmm3, %xmm1
    movsd   %xmm1, (%r9,%rdi,8)
    incq    %rdi
    jmp     .p2_scale_tail
.p2_scale_done:

    movq    %rsi, %rax
    imulq   24(%rsp), %rax
    leaq    (%rbx,%rax,8), %r10       # r10 = tmp row i

    xorq    %rdi, %rdi                # j = 0
.p2_j_loop:
    cmpq    24(%rsp), %rdi
    jge     .p2_j_end

    movsd   (%r10,%rdi,8), %xmm2      # t = tmp[i][j]
    vbroadcastsd %xmm2, %ymm2

    movq    %rdi, %rax
    imulq   40(%rsp), %rax
    leaq    (%r14,%rax,8), %r11       # r11 = C row j

    xorq    %rcx, %rcx                # l = 0
.p2_l_loop:
    movq    40(%rsp), %rax
    subq    %rcx, %rax
    cmpq    $4, %rax
    jl      .p2_l_tail
    vmovupd (%r11,%rcx,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%r9,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r9,%rcx,8)
    addq    $4, %rcx
    jmp     .p2_l_loop
.p2_l_tail:
    cmpq    40(%rsp), %rcx
    jge     .p2_l_done
    movsd   (%r11,%rcx,8), %xmm1
    mulsd   %xmm2, %xmm1
    addsd   (%r9,%rcx,8), %xmm1
    movsd   %xmm1, (%r9,%rcx,8)
    incq    %rcx
    jmp     .p2_l_tail
.p2_l_done:
    incq    %rdi
    jmp     .p2_j_loop
.p2_j_end:
    incq    %rsi
    jmp     .p2_i_loop
.p2_i_end:

    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm2, .-mm2
