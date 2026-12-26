.code64
.globl mm2
.text
.type mm2, @function

mm2:
    # Entry: rdi=ni, rsi=nj, rdx=nk, rcx=nl, r8=tmp, r9=A
    #        [rsp+8]=B, [rsp+16]=C, [rsp+24]=D
    #        xmm0=alpha, xmm1=beta

    # Read stack args into caller-saved registers (before touching stack)
    movq    8(%rsp), %r10      # r10 = B
    movq    16(%rsp), %r11     # r11 = C

    # Set up frame (16-byte aligned: entry rsp is 8 mod 16, after push rbp it's 0 mod 16)
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $96, %rsp

    # Save callee-saved registers
    movq    %rbx, 88(%rsp)
    movq    %r12, 80(%rsp)
    movq    %r13, 72(%rsp)
    movq    %r14, 64(%rsp)
    movq    %r15, 56(%rsp)

    # Assign parameters to registers
    movq    %rdi, %r14         # r14 = ni
    movq    %rsi, %r15         # r15 = nj
    movq    %rdx, %r13         # r13 = nk
    movq    %rcx, %r12         # r12 = nl
    movq    32(%rbp), %rbx     # rbx = D
    # r8=tmp, r9=A, r10=B, r11=C

    # Save scalar args to stack
    movsd   %xmm0, 0(%rsp)     # alpha
    movsd   %xmm1, 8(%rsp)     # beta

    # Precompute strides in bytes
    movq    %r15, %rax         # nj
    salq    $3, %rax
    movq    %rax, 16(%rsp)     # 16(%rsp) = nj*8 (stride for B)
    movq    %r12, %rax         # nl
    salq    $3, %rax
    movq    %rax, 24(%rsp)     # 24(%rsp) = nl*8 (stride for C)

    # ================================================================
    # Phase 1: tmp[i][j] = sum_{k=0}^{nk-1} A[i][k] * B[k][j]
    # A: ni x nk, B: nk x nj (row-major)
    # ================================================================
    xorq    %rcx, %rcx         # i = 0
.Lp1_i:
    cmpq    %r14, %rcx
    jge     .Lp1_done

    # rax = &A[i][0] = A + i*nk*8
    movq    %rcx, %rax
    imulq   %r13, %rax
    salq    $3, %rax
    leaq    (%r9, %rax), %rax

    xorq    %rdx, %rdx         # j = 0
.Lp1_j:
    cmpq    %r15, %rdx
    jge     .Lp1_j_done

    # rdi = &B[0][j] = B + j*8
    movq    %rdx, %rdi
    salq    $3, %rdi
    leaq    (%r10, %rdi), %rdi

    # k-loop: accumulate A[i][k] * B[k][j]
    xorpd   %xmm0, %xmm0
    xorq    %rsi, %rsi         # k = 0
.Lp1_k:
    cmpq    %r13, %rsi
    jge     .Lp1_k_done
    movsd   (%rax), %xmm1
    mulsd   (%rdi), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rax           # A[i][k+1]
    addq    16(%rsp), %rdi     # B[k+1][j]
    incq    %rsi
    jmp     .Lp1_k
.Lp1_k_done:

    # Store tmp[i][j] = tmp + (i*nj + j)*8
    movq    %rcx, %rax
    imulq   %r15, %rax
    addq    %rdx, %rax
    salq    $3, %rax
    leaq    (%r8, %rax), %rax
    movsd   %xmm0, (%rax)

    incq    %rdx
    jmp     .Lp1_j
.Lp1_j_done:

    incq    %rcx
    jmp     .Lp1_i
.Lp1_done:

    # ================================================================
    # Phase 2: D[i][l] = alpha*(tmp*C)[i][l] + beta*D[i][l]
    # tmp: ni x nj, C: nj x nl (row-major)
    # ================================================================
    xorq    %rcx, %rcx         # i = 0
.Lp2_i:
    cmpq    %r14, %rcx
    jge     .Lp2_done

    # rax = &tmp[i][0] = tmp + i*nj*8
    movq    %rcx, %rax
    imulq   %r15, %rax
    salq    $3, %rax
    leaq    (%r8, %rax), %rax

    xorq    %rdx, %rdx         # l = 0
.Lp2_l:
    cmpq    %r12, %rdx
    jge     .Lp2_l_done

    # rdi = &C[0][l] = C + l*8
    movq    %rdx, %rdi
    salq    $3, %rdi
    leaq    (%r11, %rdi), %rdi

    # j-loop: accumulate tmp[i][j] * C[j][l]
    xorpd   %xmm0, %xmm0
    xorq    %rsi, %rsi         # j = 0
.Lp2_j:
    cmpq    %r15, %rsi
    jge     .Lp2_j_done
    movsd   (%rax), %xmm1
    mulsd   (%rdi), %xmm1
    addsd   %xmm1, %xmm0
    addq    $8, %rax           # tmp[i][j+1]
    addq    24(%rsp), %rdi     # C[j+1][l]
    incq    %rsi
    jmp     .Lp2_j
.Lp2_j_done:

    # D[i][l] = alpha*sum + beta*D[i][l]
    # &D[i][l] = D + (i*nl + l)*8
    movq    %rcx, %rax
    imulq   %r12, %rax
    addq    %rdx, %rax
    salq    $3, %rax
    leaq    (%rbx, %rax), %rax

    movsd   (%rax), %xmm1      # old D[i][l]
    movsd   0(%rsp), %xmm2     # alpha
    mulsd   %xmm2, %xmm0       # alpha * sum
    movsd   8(%rsp), %xmm2     # beta
    mulsd   %xmm2, %xmm1       # beta * old_D
    addsd   %xmm1, %xmm0       # result
    movsd   %xmm0, (%rax)      # store

    incq    %rdx
    jmp     .Lp2_l
.Lp2_l_done:

    incq    %rcx
    jmp     .Lp2_i
.Lp2_done:

    # Epilogue: restore callee-saved registers
    movq    88(%rsp), %rbx
    movq    80(%rsp), %r12
    movq    72(%rsp), %r13
    movq    64(%rsp), %r14
    movq    56(%rsp), %r15

    movq    %rbp, %rsp
    popq    %rbp
    ret

.size mm2, .-mm2
