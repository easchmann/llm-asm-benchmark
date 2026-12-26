    .globl  gemm
    .text
gemm:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15    # ni
    pushq   %r14    # nj
    pushq   %r13    # nk
    pushq   %r12    # C base
    pushq   %rbx    # A base
    # B base will stay in %r10 throughout
    # Stack: need room for alpha, beta, and one double temp

    # spill: alpha at -48(%rbp), beta at -56(%rbp), temp at -64(%rbp)
    subq    $24, %rsp   # gives us -48,-56,-64 relative to rbp? 
    # -8=r15, -16=r14, -24=r13, -32=r12, -40=rbx, then -48=-48(%rbp), -56=-56(%rbp), -64=-64(%rbp)

    movq    %rdi, %r15
    movq    %rsi, %r14
    movq    %rdx, %r13
    movq    %rcx, %r12
    movq    %r8,  %rbx
    movq    %r9,  %r10          # B base in r10
    movsd   %xmm0, -48(%rbp)    # alpha
    movsd   %xmm1, -56(%rbp)    # beta

    xorl    %r8d, %r8d          # i = 0
.Li_loop:
    cmpq    %r15, %r8
    jge     .Ldone

    # r11 = &A[i][0] = A + i*nk*8
    movq    %r8, %rax
    imulq   %r13, %rax
    leaq    (%rbx,%rax,8), %r11

    # rdi = &C[i][0] = C + i*nj*8
    movq    %r8, %rax
    imulq   %r14, %rax
    leaq    (%r12,%rax,8), %rdi

    # --- Scale C row by beta ---
    vbroadcastsd -56(%rbp), %ymm7   # ymm7 = beta
    movq    %rdi, %rcx
    movq    %r14, %rdx
.Lbeta_vec:
    cmpq    $4, %rdx
    jl      .Lbeta_tail
    vmovupd (%rcx), %ymm2
    vmulpd  %ymm7, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx)
    addq    $32, %rcx
    subq    $4, %rdx
    jmp     .Lbeta_vec
.Lbeta_tail:
    testq   %rdx, %rdx
    jz      .Lbeta_done
    movsd   (%rcx), %xmm2
    mulsd   -56(%rbp), %xmm2
    movsd   %xmm2, (%rcx)
    addq    $8, %rcx
    decq    %rdx
    jmp     .Lbeta_tail
.Lbeta_done:

    # --- k loop ---
    xorl    %r9d, %r9d          # k = 0
.Lk_loop:
    cmpq    %r13, %r9
    jge     .Lk_done

    # a = alpha * A[i][k], broadcast to ymm0
    movsd   -48(%rbp), %xmm3
    mulsd   (%r11,%r9,8), %xmm3
    movsd   %xmm3, -64(%rbp)
    vbroadcastsd -64(%rbp), %ymm0   # ymm0 = a = alpha*A[i][k]

    # rsi = &B[k][0] = B + k*nj*8
    movq    %r9, %rax
    imulq   %r14, %rax
    leaq    (%r10,%rax,8), %rsi     # rsi = &B[k][0]

    movq    %rsi, %rcx              # B cursor
    movq    %rdi, %rdx              # C cursor

    # Actually let's restructure to use a single loop counting j
    movq    %r14, %r5               # j count (5th arg register... but r5 is caller-saved... it's fine since no calls)

.Lj_vec:
    cmpq    $4, %r5
    jl      .Lj_tail
    vmovupd (%rcx), %ymm1        # B[k][j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm1  # a * B
    vaddpd  (%rdx), %ymm1, %ymm2 # C += ...  (read C, add to ymm1)
    vmovupd %ymm2, (%rdx)        # write back
    addq    $32, %rcx
    addq    $32, %rdx
    subq    $4, %r5
    jmp     .Lj_vec
.Lj_tail:
    testq   %r5, %r5
    jz      .Lj_done
    movsd   (%rcx), %xmm1
    mulsd   %xmm0, %xmm1        # wait, %xmm0's low 64 bits = a? 
    # Actually vbroadcastsd puts the value in all lanes, so xmm0 low 64 bits = a. Yes.
    addsd   (%rdx), %xmm1
    movsd   %xmm1, (%rdx)
    addq    $8, %rcx
    addq    $8, %rdx
    decq    %r5
    jmp     .Lj_tail
.Lj_done:

    addq    $1, %r9
    jmp     .Lk_loop
.Lk_done:

    addq    $1, %r8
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
