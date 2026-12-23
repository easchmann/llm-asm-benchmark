# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# D = alpha*A*B*C + beta*D
# tmp (ni x nj) is scratch space holding alpha*A*B.
#
# SysV ABI: rdi=ni, rsi=nj, rdx=nk, rcx=nl, xmm0=alpha, xmm1=beta,
#           r8=tmp, r9=A, [rsp+8]=B, [rsp+16]=C, [rsp+24]=D

    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    # 6 pushes = 48 bytes. Incoming stack args (B,C,D), originally at
    # [rsp0+8]/[+16]/[+24], are now at [rsp+56]/[+64]/[+72].
    movq    56(%rsp), %r14          # B pointer  (kept live whole function)
    movq    64(%rsp), %r15          # C pointer  (kept live whole function)
    movq    72(%rsp), %rbp          # D pointer  (kept live whole function)

    movq    %rdi, %rbx               # ni (kept live whole function)

    subq    $48, %rsp
    movq    %rsi, 0(%rsp)             # nj
    movq    %rdx, 8(%rsp)             # nk
    movq    %rcx, 16(%rsp)            # nl
    movq    %r8,  24(%rsp)            # tmp pointer
    movq    %r9,  32(%rsp)            # A pointer

    movapd  %xmm0, %xmm14              # alpha, kept live whole function
    movapd  %xmm1, %xmm15              # beta,  kept live whole function

    #===============================================================
    # Step 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    #===============================================================
    xorq    %rax, %rax                # i = 0
.s1_i_loop:
    cmpq    %rbx, %rax
    jge     .s1_i_done

    movq    0(%rsp), %rcx             # nj
    movq    %rax, %r8
    imulq   %rcx, %r8                 # i*nj
    movq    24(%rsp), %r9             # tmp
    leaq    (%r9,%r8,8), %r12         # r12 = tmp row ptr (persists through k-loop)

    # zero tmp row (nj doubles)
    xorq    %r11, %r11
.s1_zero_loop:
    movq    %rcx, %r9
    subq    %r11, %r9
    cmpq    $4, %r9
    jl      .s1_zero_tail
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r12,%r11,8)
    addq    $4, %r11
    jmp     .s1_zero_loop
.s1_zero_tail:
    cmpq    %rcx, %r11
    jge     .s1_zero_done
    xorpd   %xmm0, %xmm0
    movsd   %xmm0, (%r12,%r11,8)
    incq    %r11
    jmp     .s1_zero_tail
.s1_zero_done:

    movq    8(%rsp), %r9              # nk
    movq    32(%rsp), %r10            # A
    movq    %rax, %r8
    imulq   %r9, %r8                  # i*nk
    leaq    (%r10,%r8,8), %r13        # r13 = A row ptr (persists through k-loop)

    xorq    %r8, %r8                  # k = 0
.s1_k_loop:
    movq    8(%rsp), %r9              # nk
    cmpq    %r9, %r8
    jge     .s1_k_done

    movsd   (%r13,%r8,8), %xmm2
    mulsd   %xmm14, %xmm2             # aik = alpha * A[i][k]
    vmovddup %xmm2, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3     # broadcast aik to 4 lanes

    movq    0(%rsp), %rcx             # nj
    movq    %r8, %rsi
    imulq   %rcx, %rsi                # k*nj
    leaq    (%r14,%rsi,8), %rdi       # rdi = B row ptr

    xorq    %r11, %r11                # j = 0
.s1_j_loop:
    movq    %rcx, %r9
    subq    %r11, %r9
    cmpq    $4, %r9
    jl      .s1_j_tail
    vmovupd (%rdi,%r11,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%r12,%r11,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r12,%r11,8)
    addq    $4, %r11
    jmp     .s1_j_loop
.s1_j_tail:
    cmpq    %rcx, %r11
    jge     .s1_j_done
    movsd   (%rdi,%r11,8), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   (%r12,%r11,8), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r12,%r11,8)
    incq    %r11
    jmp     .s1_j_tail
.s1_j_done:
    incq    %r8
    jmp     .s1_k_loop
.s1_k_done:
    incq    %rax
    jmp     .s1_i_loop
.s1_i_done:

    #===============================================================
    # Step 2: D[i][l] = beta*D[i][l] + sum_j tmp[i][j]*C[j][l]
    #===============================================================
    xorq    %rax, %rax                # i = 0
.s2_i_loop:
    cmpq    %rbx, %rax
    jge     .s2_i_done

    movq    16(%rsp), %rcx            # nl
    movq    %rax, %r8
    imulq   %rcx, %r8                 # i*nl
    leaq    (%rbp,%r8,8), %r12        # r12 = D row ptr (persists through j-loop)

    # D row *= beta
    vmovddup %xmm15, %xmm6
    vinsertf128 $1, %xmm6, %ymm6, %ymm6     # beta broadcast

    xorq    %r11, %r11                # l = 0
.s2_scale_loop:
    movq    %rcx, %r9
    subq    %r11, %r9
    cmpq    $4, %r9
    jl      .s2_scale_tail
    vmovupd (%r12,%r11,8), %ymm7
    vmulpd  %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%r12,%r11,8)
    addq    $4, %r11
    jmp     .s2_scale_loop
.s2_scale_tail:
    cmpq    %rcx, %r11
    jge     .s2_scale_done
    movsd   (%r12,%r11,8), %xmm7
    mulsd   %xmm15, %xmm7
    movsd   %xmm7, (%r12,%r11,8)
    incq    %r11
    jmp     .s2_scale_tail
.s2_scale_done:

    movq    0(%rsp), %r9              # nj
    movq    24(%rsp), %r10            # tmp
    movq    %rax, %r8
    imulq   %r9, %r8                  # i*nj
    leaq    (%r10,%r8,8), %r13        # r13 = tmp row ptr (persists through j-loop)

    xorq    %r8, %r8                  # j = 0
.s2_j_loop:
    movq    0(%rsp), %r9              # nj
    cmpq    %r9, %r8
    jge     .s2_j_done

    movsd   (%r13,%r8,8), %xmm2       # t = tmp[i][j]
    vmovddup %xmm2, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3     # broadcast t

    movq    16(%rsp), %rcx            # nl
    movq    %r8, %rsi
    imulq   %rcx, %rsi                # j*nl
    leaq    (%r15,%rsi,8), %rdi       # rdi = C row ptr

    xorq    %r11, %r11                # l = 0
.s2_l_loop:
    movq    %rcx, %r9
    subq    %r11, %r9
    cmpq    $4, %r9
    jl      .s2_l_tail
    vmovupd (%rdi,%r11,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vmovupd (%r12,%r11,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r12,%r11,8)
    addq    $4, %r11
    jmp     .s2_l_loop
.s2_l_tail:
    cmpq    %rcx, %r11
    jge     .s2_l_done
    movsd   (%rdi,%r11,8), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   (%r12,%r11,8), %xmm5
    addsd   %xmm4, %xmm5
    movsd   %xmm5, (%r12,%r11,8)
    incq    %r11
    jmp     .s2_l_tail
.s2_l_done:
    incq    %r8
    jmp     .s2_j_loop
.s2_j_done:
    incq    %rax
    jmp     .s2_i_loop
.s2_i_done:

    addq    $48, %rsp
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size mm2, .-mm2
