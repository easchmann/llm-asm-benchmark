.text
.globl mm2
.type mm2, @function
.p2align 4, 0x90

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    subq    $96, %rsp

    # Spill args
    movq    %rdi, 0(%rsp)        # ni
    movq    %rsi, 8(%rsp)        # nj
    movq    %rdx, 16(%rsp)       # nk
    movq    %rcx, 24(%rsp)       # nl
    movq    %r8, 32(%rsp)        # tmp
    movq    %r9, 40(%rsp)        # A
    movq    16(%rbp), %rax
    movq    %rax, 48(%rsp)       # B
    movq    24(%rbp), %rax
    movq    %rax, 56(%rsp)       # C
    movq    32(%rbp), %rax
    movq    %rax, 64(%rsp)       # D
    vmovsd  %xmm0, 72(%rsp)      # alpha
    vmovsd  %xmm1, 80(%rsp)      # beta

    # ============ PASS 1: tmp = alpha * (A * B) ============
    xorq    %r8, %r8               # i
.L1_i:
    movq    0(%rsp), %rax
    cmpq    %rax, %r8
    jge     .L1_done

    # r12 = &tmp[i][0]
    movq    %r8, %r12
    imulq   8(%rsp), %r12
    movq    32(%rsp), %rax
    leaq    (%rax, %r12, 8), %r12

    # r13 = &A[i][0]
    movq    %r8, %r13
    imulq   16(%rsp), %r13
    movq    40(%rsp), %rax
    leaq    (%rax, %r13, 8), %r13

    # Zero tmp row
    movq    %r12, %rdi
    movq    8(%rsp), %rdx
    vpxor   %ymm15, %ymm15, %ymm15
.L1_zero:
    cmpq    $4, %rdx
    jb      .L1_zero_sc
    vmovapd %ymm15, (%rdi)
    addq    $32, %rdi
    subq    $4, %rdx
    jmp     .L1_zero
.L1_zero_sc:
    testq   %rdx, %rdx
    jz      .L1_zero_done
    vmovsd  %xmm15, (%rdi)
    addq    $8, %rdi
    decq    %rdx
    jmp     .L1_zero_sc
.L1_zero_done:

    # k loop: tmp[i][j] += A[i][k] * B[k][j]
    xorq    %r9, %r9
.L1_k:
    movq    16(%rsp), %rax
    cmpq    %rax, %r9
    jge     .L1_k_done

    vbroadcastsd (%r13, %r9, 8), %ymm1

    # r14 = &B[k][0]
    movq    %r9, %r14
    imulq   8(%rsp), %r14
    movq    48(%rsp), %rax
    leaq    (%rax, %r14, 8), %r14

    movq    %r14, %rsi
    movq    %r12, %rdi
    movq    8(%rsp), %rdx
.L1_jv:
    cmpq    $4, %rdx
    jb      .L1_js
    vmovupd (%rsi), %ymm2
    vmovupd (%rdi), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rdx
    jmp     .L1_jv
.L1_js:
    testq   %rdx, %rdx
    jz      .L1_js_done
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdi), %xmm3
    vfmadd231sd %xmm1, %xmm2, %xmm3
    vmovsd  %xmm3, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rdx
    jmp     .L1_js
.L1_js_done:

    incq    %r9
    jmp     .L1_k
.L1_k_done:

    # Scale tmp row by alpha
    vbroadcastsd 72(%rsp), %ymm1
    movq    %r12, %rdi
    movq    8(%rsp), %rdx
.L1_scale:
    cmpq    $4, %rdx
    jb      .L1_scale_sc
    vmovupd (%rdi), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rdi)
    addq    $32, %rdi
    subq    $4, %rdx
    jmp     .L1_scale
.L1_scale_sc:
    testq   %rdx, %rdx
    jz      .L1_scale_done
    vmovsd  (%rdi), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdi)
    addq    $8, %rdi
    decq    %rdx
    jmp     .L1_scale_sc
.L1_scale_done:

    incq    %r8
    jmp     .L1_i
.L1_done:

    # ============ PASS 2: D = beta*D + tmp*C ============
    xorq    %r8, %r8               # i
.L2_i:
    movq    0(%rsp), %rax
    cmpq    %rax, %r8
    jge     .L2_done

    # r12 = &D[i][0]
    movq    %r8, %r12
    imulq   24(%rsp), %r12
    movq    64(%rsp), %rax
    leaq    (%rax, %r12, 8), %r12

    # r13 = &tmp[i][0]
    movq    %r8, %r13
    imulq   8(%rsp), %r13
    movq    32(%rsp), %rax
    leaq    (%rax, %r13, 8), %r13

    # Scale D row by beta
    vbroadcastsd 80(%rsp), %ymm15
    movq    %r12, %rdi
    movq    24(%rsp), %rdx        # nl
.L2_scale:
    cmpq    $4, %rdx
    jb      .L2_scale_sc
    vmovupd (%rdi), %ymm0
    vmulpd  %ymm15, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)
    addq    $32, %rdi
    subq    $4, %rdx
    jmp     .L2_scale
.L2_scale_sc:
    testq   %rdx, %rdx
    jz      .L2_scale_done
    vmovsd  (%rdi), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdi)
    addq    $8, %rdi
    decq    %rdx
    jmp     .L2_scale_sc
.L2_scale_done:

    # j loop: D[i][l] += tmp[i][j] * C[j][l]
    xorq    %r9, %r9               # j
.L2_j:
    movq    8(%rsp), %rax
    cmpq    %rax, %r9
    jge     .L2_j_done

    vbroadcastsd (%r13, %r9, 8), %ymm1

    # r14 = &C[j][0]
    movq    %r9, %r14
    imulq   24(%rsp), %r14
    movq    56(%rsp), %rax
    leaq    (%rax, %r14, 8), %r14

    movq    %r14, %rsi
    movq    %r12, %rdi
    movq    24(%rsp), %rdx
.L2_lv:
    cmpq    $4, %rdx
    jb      .L2_ls
    vmovupd (%rsi), %ymm2
    vmovupd (%rdi), %ymm3
    vfmadd231pd %ymm1, %ymm2, %ymm3
    vmovupd %ymm3, (%rdi)
    addq    $32, %rsi
    addq    $32, %rdi
    subq    $4, %rdx
    jmp     .L2_lv
.L2_ls:
    testq   %rdx, %rdx
    jz      .L2_ls_done
    vmovsd  (%rsi), %xmm2
    vmovsd  (%rdi), %xmm3
    vfmadd231sd %xmm1, %xmm2, %xmm3
    vmovsd  %xmm3, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rdx
    jmp     .L2_ls
.L2_ls_done:

    incq    %r9
    jmp     .L2_j
.L2_j_done:

    incq    %r8
    jmp     .L2_i
.L2_done:

    vzeroupper
    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .note.GNU-stack,"",@progbits
