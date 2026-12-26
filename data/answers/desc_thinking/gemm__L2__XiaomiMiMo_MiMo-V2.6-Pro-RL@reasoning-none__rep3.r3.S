    .globl  gemm
    .text
gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx
    subq    $24, %rsp

    # Register use:
    #   r15 = ni
    #   r14 = nj
    #   r13 = nk
    #   r12 = C base
    #   rbx = A base
    #   r11 = B base   (kept constant; r11 is caller-save and we make no calls)
    # Stack slots:
    #   -48(%rbp) = alpha
    #   -56(%rbp) = beta
    #   -64(%rbp) = scalar temp 'a'

    movq    %rdi, %r15          # ni
    movq    %rsi, %r14          # nj
    movq    %rdx, %r13          # nk
    movq    %rcx, %r12          # C
    movq    %r8,  %rbx          # A
    movq    %r9,  %r11          # B
    movsd   %xmm0, -48(%rbp)    # alpha
    movsd   %xmm1, -56(%rbp)    # beta

    xorl    %r10d, %r10d        # i = 0
.Li_loop:
    cmpq    %r15, %r10
    jge     .Ldone

    # r8 = Arow = A + i*nk
    movq    %r10, %rax
    imulq   %r13, %rax
    leaq    (%rbx,%rax,8), %r8

    # r9 = Crow = C + i*nj
    movq    %r10, %rax
    imulq   %r14, %rax
    leaq    (%r12,%rax,8), %r9

    # ---- 1) Crow *= beta ----
    vbroadcastsd -56(%rbp), %ymm0   # ymm0 = beta (all 4 lanes)
    movq    %r9, %rcx            # pointer into Crow
    movq    %r14, %rdx           # count
.Lbeta_vec:
    cmpq    $4, %rdx
    jl      .Lbeta_tail
    vmovupd (%rcx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rcx)
    addq    $32, %rcx
    subq    $4, %rdx
    jmp     .Lbeta_vec
.Lbeta_tail:
    testq   %rdx, %rdx
    jz      .Lbeta_done
    movsd   (%rcx), %xmm1
    mulsd   -56(%rbp), %xmm1
    movsd   %xmm1, (%rcx)
    addq    $8, %rcx
    decq    %rdx
    jmp     .Lbeta_tail
.Lbeta_done:

    # ---- 2) Crow += alpha * sum_k Arow[k] * B[k][*] ----
    xorl    %esi, %esi           # k = 0
    movq    %r11, %rdi           # rdi = B pointer to row k (starts at B[0][*])
.Lk_loop:
    cmpq    %r13, %rsi
    jge     .Lk_done

    # a = alpha * Arow[k]; broadcast to ymm1
    movsd   -48(%rbp), %xmm0
    mulsd   (%r8,%rsi,8), %xmm0
    movsd   %xmm0, -64(%rbp)
    vbroadcastsd -64(%rbp), %ymm1   # ymm1 = a (all 4 lanes)

    movq    %rdi, %rax           # B cursor
    movq    %r9,  %rcx           # C cursor
    movq    %r14, %rdx           # j count
.Lj_vec:
    cmpq    $4, %rdx
    jl      .Lj_tail
    vmovupd (%rax), %ymm2        # B[k][j..j+3]
    vmovupd (%rcx), %ymm3        # C[i][j..j+3]
    vmulpd  %ymm1, %ymm2, %ymm2  # ymm2 = a * B
    vaddpd  %ymm2, %ymm3, %ymm3  # ymm3 += ymm2
    vmovupd %ymm3, (%rcx)
    addq    $32, %rax
    addq    $32, %rcx
    subq    $4, %rdx
    jmp     .Lj_vec
.Lj_tail:
    testq   %rdx, %rdx
    jz      .Lj_done
    movsd   (%rax), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   (%rcx), %xmm2
    movsd   %xmm2, (%rcx)
    addq    $8, %rax
    addq    $8, %rcx
    decq    %rdx
    jmp     .Lj_tail
.Lj_done:

    addq    %r14, %rdi           # advance B pointer to next row (+= nj)
    addq    $1, %rsi
    jmp     .Lk_loop
.Lk_done:

    addq    $1, %r10
    jmp     .Li_loop

.Ldone:
    addq    $24, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .section .note.GNU-stack, "", @progbits
