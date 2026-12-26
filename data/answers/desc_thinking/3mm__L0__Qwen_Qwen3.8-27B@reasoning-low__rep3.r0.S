.section .text
.globl mm3
.type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $64, %rsp

    movq    %r12, -8(%rbp)
    movq    %r13, -16(%rbp)
    movq    %r14, -24(%rbp)
    movq    %r15, -32(%rbp)
    movq    %r11, -40(%rbp)
    movq    %r10, -48(%rbp)

    # Load arguments
    movq    %rdi, %r12      # ni
    movq    %rsi, %r13      # nj
    movq    %rdx, %r14      # nk
    movq    %rcx, %r15      # nl
    movq    %r8,  %r11      # nm
    movq    %r9,  %r10      # E
    movq    %r10, -56(%rbp) # save E pointer for phase 3

    # ============================================
    # Phase 1: E = A * B
    # A: ni x nk, B: nk x nj, E: ni x nj
    # rows=r12(ni), kdim=r14(nk), cols=r13(nj)
    # ============================================
    movq    16(%rbp), %r9       # A base
    movq    24(%rbp), %r8       # B base
    # r10 = E (output)

    # r11 = B row stride = nj * 8
    movq    %r13, %r11
    shlq    $3, %r11

    xorq    %rax, %rax          # i = 0
.Lp1_i:
    cmpq    %r12, %rax
    jge     .Lp1_done

    # rsi = A + i*nk*8
    movq    %rax, %rsi
    imulq   %r14, %rsi
    shlq    $3, %rsi
    addq    %r9, %rsi

    # rdi = E + i*nj*8
    movq    %rax, %rdi
    imulq   %r13, %rdi
    shlq    $3, %rdi
    addq    %r10, %rdi

    # Vector loop: 4 columns at a time
    movq    %r13, %rcx
    shrq    $2, %rcx            # rcx = nj/4 groups
    xorq    %rbx, %rbx          # rbx = column offset

.Lp1_jvec:
    testq   %rcx, %rcx
    jle     .Lp1_jrem

    vpxor   %ymm0, %ymm0, %ymm0
    leaq    (%r8,%rbx,8), %r15 # r15 = B + j*8

    xorq    %rdx, %rdx          # k = 0
.Lp1_kvec:
    cmpq    %r14, %rdx
    jge     .Lp1_jvec_store
    vbroadcastsd (%rsi,%rdx,8), %ymm2
    vmovupd (%r15), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    %r11, %r15
    incq    %rdx
    jmp     .Lp1_kvec
.Lp1_jvec_store:
    vmovupd %ymm0, (%rdi,%rbx,8)
    addq    $4, %rbx
    decq    %rcx
    jmp     .Lp1_jvec

.Lp1_jrem:
    cmpq    %r13, %rbx
    jge     .Lp1_i_next
.Lp1_jrem_loop:
    leaq    (%r8,%rbx,8), %r15
    xorpd   %xmm0, %xmm0
    xorq    %rdx, %rdx
.Lp1_jrem_k:
    cmpq    %r14, %rdx
    jge     .Lp1_jrem_store
    movsd   (%rsi,%rdx,8), %xmm1
    movsd   (%r15), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    %r11, %r15
    incq    %rdx
    jmp     .Lp1_jrem_k
.Lp1_jrem_store:
    movsd   %xmm0, (%rdi,%rbx,8)
    incq    %rbx
    cmpq    %r13, %rbx
    jb      .Lp1_jrem_loop

.Lp1_i_next:
    incq    %rax
    jmp     .Lp1_i
.Lp1_done:

    # Restore r11 = nm
    movq    -40(%rbp), %r11

    # ============================================
    # Phase 2: F = C * D
    # C: nj x nm, D: nm x nl, F: nj x nl
    # rows=r13(nj), kdim=r11(nm), cols=r15(nl)
    # D_row_stride = nl*8 -> r14
    # ============================================
    movq    40(%rbp), %r9       # C base
    movq    48(%rbp), %r8       # D base
    movq    32(%rbp), %r10      # F base (output)

    movq    %r15, %r14
    shlq    $3, %r14            # r14 = nl * 8

    xorq    %rax, %rax
.Lp2_i:
    cmpq    %r13, %rax
    jge     .Lp2_done

    # rsi = C + i*nm*8
    movq    %rax, %rsi
    imulq   %r11, %rsi
    shlq    $3, %rsi
    addq    %r9, %rsi

    # rdi = F + i*nl*8
    movq    %rax, %rdi
    imulq   %r15, %rdi
    shlq    $3, %rdi
    addq    %r10, %rdi

    movq    %r15, %rcx
    shrq    $2, %rcx
    xorq    %rbx, %rbx

.Lp2_jvec:
    testq   %rcx, %rcx
    jle     .Lp2_jrem

    vpxor   %ymm0, %ymm0, %ymm0
    leaq    (%r8,%rbx,8), %r15

    xorq    %rdx, %rdx
.Lp2_kvec:
    cmpq    %r11, %rdx
    jge     .Lp2_jvec_store
    vbroadcastsd (%rsi,%rdx,8), %ymm2
    vmovupd (%r15), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    %r14, %r15
    incq    %rdx
    jmp     .Lp2_kvec
.Lp2_jvec_store:
    vmovupd %ymm0, (%rdi,%rbx,8)
    addq    $4, %rbx
    decq    %rcx
    jmp     .Lp2_jvec

.Lp2_jrem:
    cmpq    %r15, %rbx
    jge     .Lp2_i_next
.Lp2_jrem_loop:
    leaq    (%r8,%rbx,8), %r15
    xorpd   %xmm0, %xmm0
    xorq    %rdx, %rdx
.Lp2_jrem_k:
    cmpq    %r11, %rdx
    jge     .Lp2_jrem_store
    movsd   (%rsi,%rdx,8), %xmm1
    movsd   (%r15), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    %r14, %r15
    incq    %rdx
    jmp     .Lp2_jrem_k
.Lp2_jrem_store:
    movsd   %xmm0, (%rdi,%rbx,8)
    incq    %rbx
    cmpq    %r15, %rbx
    jb      .Lp2_jrem_loop

.Lp2_i_next:
    incq    %rax
    jmp     .Lp2_i
.Lp2_done:

    # ============================================
    # Phase 3: G = E * F
    # E: ni x nj, F: nj x nl, G: ni x nl
    # rows=r12(ni), kdim=r13(nj), cols=r15(nl)
    # F_row_stride = nl*8 -> r14
    # ============================================
    movq    -56(%rbp), %r9      # E base (restored)
    movq    32(%rbp), %r8       # F base
    movq    56(%rbp), %r10      # G base (output)

    movq    %r15, %r14
    shlq    $3, %r14            # r14 = nl * 8

    xorq    %rax, %rax
.Lp3_i:
    cmpq    %r12, %rax
    jge     .Lp3_done

    # rsi = E + i*nj*8
    movq    %rax, %rsi
    imulq   %r13, %rsi
    shlq    $3, %rsi
    addq    %r9, %rsi

    # rdi = G + i*nl*8
    movq    %rax, %rdi
    imulq   %r15, %rdi
    shlq    $3, %rdi
    addq    %r10, %rdi

    movq    %r15, %rcx
    shrq    $2, %rcx
    xorq    %rbx, %rbx

.Lp3_jvec:
    testq   %rcx, %rcx
    jle     .Lp3_jrem

    vpxor   %ymm0, %ymm0, %ymm0
    leaq    (%r8,%rbx,8), %r15

    xorq    %rdx, %rdx
.Lp3_kvec:
    cmpq    %r13, %rdx
    jge     .Lp3_jvec_store
    vbroadcastsd (%rsi,%rdx,8), %ymm2
    vmovupd (%r15), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    %r14, %r15
    incq    %rdx
    jmp     .Lp3_kvec
.Lp3_jvec_store:
    vmovupd %ymm0, (%rdi,%rbx,8)
    addq    $4, %rbx
    decq    %rcx
    jmp     .Lp3_jvec

.Lp3_jrem:
    cmpq    %r15, %rbx
    jge     .Lp3_i_next
.Lp3_jrem_loop:
    leaq    (%r8,%rbx,8), %r15
    xorpd   %xmm0, %xmm0
    xorq    %rdx, %rdx
.Lp3_jrem_k:
    cmpq    %r13, %rdx
    jge     .Lp3_jrem_store
    movsd   (%rsi,%rdx,8), %xmm1
    movsd   (%r15), %xmm2
    vmulpd  %xmm1, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    %r14, %r15
    incq    %rdx
    jmp     .Lp3_jrem_k
.Lp3_jrem_store:
    movsd   %xmm0, (%rdi,%rbx,8)
    incq    %rbx
    cmpq    %r15, %rbx
    jb      .Lp3_jrem_loop

.Lp3_i_next:
    incq    %rax
    jmp     .Lp3_i
.Lp3_done:

    # Restore callee-saved registers
    movq    -8(%rbp),  %r12
    movq    -16(%rbp), %r13
    movq    -24(%rbp), %r14
    movq    -32(%rbp), %r15
    movq    -40(%rbp), %r11
    movq    -48(%rbp), %r10

    leave
    ret

.size mm3, .-mm3

.section .note.GNU-stack,"",@progbits
