# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# Arguments (SysV AMD64):
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   rcx = nl
#   xmm0 = alpha
#   xmm1 = beta
#   r8  = tmp
#   r9  = A
#   (stack) B, C, D
#
.globl mm2
.type mm2,@function

mm2:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $32, %rsp          # scratch: [0]=alpha [8]=beta [16]=C-row ptr

    # Load B, C, D from stack (caller args, after return addr)
    # Before our pushes/sub: [rsp0+8]=B [rsp0+16]=C [rsp0+24]=D
    # We pushed 6 regs (48 bytes) + sub 32 = 80 bytes total offset
    movq    80+8(%rsp), %r10   # B
    movq    80+16(%rsp), %r11  # C
    movq    80+24(%rsp), %r12  # D

    movsd   %xmm0, 0(%rsp)     # alpha
    movsd   %xmm1, 8(%rsp)     # beta

    # Save needed pointers/sizes into callee-saved regs
    movq    %rdi, %rbx         # ni
    movq    %rsi, %r13         # nj
    movq    %rdx, %r14         # nk
    movq    %rcx, %r15         # nl
    movq    %r8,  %rbp         # tmp
    movq    %r9,  %rdi         # A
    movq    %r10, %rsi         # B
    movq    %r11, %rdx         # C
    movq    %r12, %rcx         # D

    movsd   0(%rsp), %xmm0
    movsd   8(%rsp), %xmm1
    movddup %xmm0, %xmm0       # alpha,alpha
    movddup %xmm1, %xmm1       # beta,beta

    # ---------------------------------------------------------
    # Step 1: tmp[i][j] = alpha * sum_k A[i][k]*B[k][j]
    # ---------------------------------------------------------
    xorq    %r8, %r8           # i = 0
.L_i_loop1:
    cmpq    %rbx, %r8
    jge     .L_step2

    movq    %r8, %rax
    imulq   %r13, %rax         # i*nj
    leaq    (%rbp,%rax,8), %r9 # r9 = &tmp[i][0]

    xorq    %rax, %rax         # j = 0
.L_zero_j:
    cmpq    %r13, %rax
    jge     .L_k_loop_start
    movq    $0, (%r9,%rax,8)
    incq    %rax
    jmp     .L_zero_j

.L_k_loop_start:
    xorq    %r10, %r10         # k = 0
.L_k_loop1:
    cmpq    %r14, %r10
    jge     .L_scale_row

    movq    %r8, %rax
    imulq   %r14, %rax
    addq    %r10, %rax
    movsd   (%rdi,%rax,8), %xmm2
    movddup %xmm2, %xmm2

    movq    %r10, %rax
    imulq   %r13, %rax          # k*nj
    leaq    (%rsi,%rax,8), %r11 # &B[k][0]

    xorq    %rax, %rax          # j = 0
    movq    %r13, %r12          # n = nj
    andq    $~3, %r12

.L_j_vec1:
    cmpq    %r12, %rax
    jge     .L_j_tail1

    vmovupd (%r11,%rax,8), %ymm3
    vbroadcastsd %xmm2, %ymm4
    vmulpd  %ymm3, %ymm4, %ymm5

    vmovupd (%r9,%rax,8), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r9,%rax,8)

    addq    $4, %rax
    jmp     .L_j_vec1

.L_j_tail1:
    cmpq    %r13, %rax
    jge     .L_k_next1

    movsd   (%r11,%rax,8), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%r9,%rax,8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r9,%rax,8)

    incq    %rax
    jmp     .L_j_tail1

.L_k_next1:
    incq    %r10
    jmp     .L_k_loop1

.L_scale_row:
    xorq    %rax, %rax
    movq    %r13, %r12
    andq    $~3, %r12
.L_scale_vec:
    cmpq    %r12, %rax
    jge     .L_scale_tail
    vmovupd (%r9,%rax,8), %ymm3
    vbroadcastsd %xmm0, %ymm4
    vmulpd  %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%r9,%rax,8)
    addq    $4, %rax
    jmp     .L_scale_vec
.L_scale_tail:
    cmpq    %r13, %rax
    jge     .L_i_next1
    movsd   (%r9,%rax,8), %xmm3
    mulsd   %xmm0, %xmm3
    movsd   %xmm3, (%r9,%rax,8)
    incq    %rax
    jmp     .L_scale_tail

.L_i_next1:
    incq    %r8
    jmp     .L_i_loop1

    # ---------------------------------------------------------
    # Step 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
    # ---------------------------------------------------------
.L_step2:
    xorq    %r8, %r8           # i = 0
.L_i_loop2:
    cmpq    %rbx, %r8
    jge     .L_done

    movq    %r8, %rax
    imulq   %r13, %rax          # i*nj
    leaq    (%rbp,%rax,8), %r9  # &tmp[i][0]

    movq    %r8, %rax
    imulq   %r15, %rax          # i*nl
    leaq    (%rcx,%rax,8), %r11 # &D[i][0]

    # D[i][j] *= beta  (first)
    xorq    %rax, %rax
    movq    %r15, %r12
    andq    $~3, %r12
.L_beta_vec:
    cmpq    %r12, %rax
    jge     .L_beta_tail
    vmovupd (%r11,%rax,8), %ymm3
    vbroadcastsd %xmm1, %ymm4
    vmulpd  %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .L_beta_vec
.L_beta_tail:
    cmpq    %r15, %rax
    jge     .L_k2_start
    movsd   (%r11,%rax,8), %xmm3
    mulsd   %xmm1, %xmm3
    movsd   %xmm3, (%r11,%rax,8)
    incq    %rax
    jmp     .L_beta_tail

.L_k2_start:
    xorq    %r10, %r10          # k = 0
.L_k_loop2:
    cmpq    %r13, %r10
    jge     .L_i_next2

    movsd   (%r9,%r10,8), %xmm2   # tmp[i][k]
    movddup %xmm2, %xmm2

    movq    %r10, %rax
    imulq   %r15, %rax           # k*nl
    leaq    (%rdx,%rax,8), %rax  # &C[k][0]
    movq    %rax, 16(%rsp)       # save C row pointer on stack scratch

    xorq    %rax, %rax           # j = 0
    movq    %r15, %r12
    andq    $~3, %r12
    movq    16(%rsp), %r14       # r14 (nk saved, not needed in inner loop)

.L_j_vec2:
    cmpq    %r12, %rax
    jge     .L_j_tail2

    vmovupd (%r14,%rax,8), %ymm3     # C[k][j..j+3]
    vbroadcastsd %xmm2, %ymm4
    vmulpd  %ymm3, %ymm4, %ymm5

    vmovupd (%r11,%rax,8), %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .L_j_vec2

.L_j_tail2:
    cmpq    %r15, %rax
    jge     .L_k_next2

    movsd   (%r14,%rax,8), %xmm3
    mulsd   %xmm2, %xmm3
    movsd   (%r11,%rax,8), %xmm4
    addsd   %xmm3, %xmm4
    movsd   %xmm4, (%r11,%rax,8)

    incq    %rax
    jmp     .L_j_tail2

.L_k_next2:
    incq    %r10
    jmp     .L_k_loop2

.L_i_next2:
    incq    %r8
    jmp     .L_i_loop2

.L_done:
    add     $32, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
