.text
.globl mm2
.type mm2, @function
.p2align 4, 0x90

mm2:
    # Prologue: save callee-saved registers
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Stack at this point: 8 (ret) + 8 (rbp) + 5*8 = 48 bytes used.
    # Requested stack = 5*8 = 40 (args 6..10) plus 8 pad = 48 to keep 16-alignment.
    subq    $48, %rsp

    # Spill arguments 6..10 (B, C, D, tmp, A) onto our own stack frame.
    movq    %r8,  0(%rsp)       # tmp
    movq    %r9,  8(%rsp)       # A
    movq    16(%rbp), %r10
    movq    %r10, 16(%rsp)      # B
    movq    24(%rbp), %r10
    movq    %r10, 24(%rsp)      # C
    movq    32(%rbp), %r10
    movq    %r10, 32(%rsp)      # D

    # Save dimensions we will need throughout
    movq    %rdi, 40(%rsp)      # ni
    movq    %rdx, %r8           # r8 = nk
    movq    %rcx, %r9           # r9 = nl
    movq    %rsi, %r10          # r10 = nj

    # ---------- PASS 1: tmp = alpha * (A * B) ----------
    # Stream tmp rows; accumulate over k.
    movq    40(%rsp), %r11      # i
    xorq    %rax, %rax
    vmovsd  %xmm0, %xmm0, %xmm8 # keep alpha in xmm8 for scalar use
.P1_i:
    cmpq    %r11, %rax
    jge     .P1_done

    # tmp_i = tmp + i*nj ; A_i = A + i*nk
    movq    %rax, %r12
    imulq   %r10, %r12
    movq    0(%rsp), %r13
    leaq    (%r13, %r12, 8), %r13   # r13 = &tmp[i][0]
    movq    %rax, %r12
    imulq   %r8, %r12
    movq    8(%rsp), %r14
    leaq    (%r14, %r12, 8), %r14   # r14 = &A[i][0]

    # zero tmp row vector-wise (4 doubles at a time)
    vpxor   %ymm9, %ymm9, %ymm9
    movq    %r13, %r15
    movq    %r10, %rcx
.Lz:
    cmpq    $4, %rcx
    jb      .Lz_tail
    vmovapd %ymm9, (%r15)
    addq    $32, %r15
    subq    $4, %rcx
    jmp     .Lz
.Lz_tail:
    testq   %rcx, %rcx
    jz      .Lz_done
    movq    %rcx, %rdx
.Lz_tail2:
    vmovsd  %xmm9, (%r15)
    addq    $8, %r15
    decq    %rdx
    jnz     .Lz_tail2
.Lz_done:

    # k loop
    xorq    %r12, %r12          # k
.P1_k:
    cmpq    %r8, %r12
    jge     .P1_k_done

    vbroadcastsd (%r14, %r12, 8), %ymm10   # ymm10 = A[i][k]
    movq    %r12, %rdx
    imulq   %r10, %rdx
    movq    16(%rsp), %rcx
    leaq    (%rcx, %rdx, 8), %rcx        # rcx = &B[k][0]

    # vector accumulate 4 at a time
    movq    %r13, %r15
    movq    %rcx, %rsi
    movq    %r10, %rdx
.P1_jv:
    cmpq    $4, %rdx
    jb      .P1_jv_done
    vmovupd (%rsi), %ymm11
    vmovupd (%r15), %ymm12
    vfmadd231pd %ymm10, %ymm11, %ymm12
    vmovupd %ymm12, (%r15)
    addq    $32, %rsi
    addq    $32, %r15
    subq    $4, %rdx
    jmp     .P1_jv
.P1_jv_done:
.P1_js:
    testq   %rdx, %rdx
    jz      .P1_j_done
    vmovsd  (%rsi), %xmm11
    vmovsd  (%r15), %xmm12
    vfmadd231sd %xmm10, %xmm11, %xmm12
    vmovsd  %xmm12, (%r15)
    addq    $8, %rsi
    addq    $8, %r15
    decq    %rdx
    jmp     .P1_js
.P1_j_done:

    incq    %r12
    jmp     .P1_k
.P1_k_done:

    # Scale tmp row by alpha
    vbroadcastsd %xmm0, %ymm10
    movq    %r13, %r15
    movq    %r10, %rcx
.P1_scale:
    cmpq    $4, %rcx
    jb      .P1_scale_scalar
    vmovupd (%r15), %ymm11
    vmulpd  %ymm10, %ymm11, %ymm11
    vmovupd %ymm11, (%r15)
    addq    $32, %r15
    subq    $4, %rcx
    jmp     .P1_scale
.P1_scale_scalar:
    testq   %rcx, %rcx
    jz      .P1_scale_done
    vmovsd  (%r15), %xmm11
    vmulsd  %xmm10, %xmm11, %xmm11
    vmovsd  %xmm11, (%r15)
    addq    $8, %r15
    decq    %rcx
    jmp     .P1_scale_scalar
.P1_scale_done:

    incq    %rax
    jmp     .P1_i
.P1_done:

    # ---------- PASS 2: D = beta*D + tmp*C ----------
    movq    40(%rsp), %r11      # ni
    xorq    %rax, %rax
.P2_i:
    cmpq    %r11, %rax
    jge     .P2_done

    # D_i = D + i*nl ; tmp_i = tmp + i*nj
    movq    %rax, %r12
    imulq   %r9, %r12
    movq    32(%rsp), %r13
    leaq    (%r13, %r12, 8), %r13   # r13 = &D[i][0]
    movq    %rax, %r12
    imulq   %r10, %r12
    movq    0(%rsp), %r14
    leaq    (%r14, %r12, 8), %r14   # r14 = &tmp[i][0]

    # First scale D row by beta (vectorized)
    vbroadcastsd %xmm1, %ymm11
    movq    %r13, %r15
    movq    %r9, %rcx
.P2_scale:
    cmpq    $4, %rcx
    jb      .P2_scale_scalar
    vmovupd (%r15), %ymm12
    vmulpd  %ymm11, %ymm12, %ymm12
    vmovupd %ymm12, (%r15)
    addq    $32, %r15
    subq    $4, %rcx
    jmp     .P2_scale
.P2_scale_scalar:
    testq   %rcx, %rcx
    jz      .P2_scale_done
    vmovsd  (%r15), %xmm12
    vmulsd  %xmm11, %xmm12, %xmm12
    vmovsd  %xmm12, (%r15)
    addq    $8, %r15
    decq    %rcx
    jmp     .P2_scale_scalar
.P2_scale_done:

    # j loop: accumulate tmp[i][j] * C[j][*] into D row
    xorq    %r12, %r12          # j
.P2_j:
    cmpq    %r10, %r12
    jge     .P2_j_done

    vbroadcastsd (%r14, %r12, 8), %ymm10   # ymm10 = tmp[i][j]
    movq    %r12, %rdx
    imulq   %r9, %rdx
    movq    24(%rsp), %rcx
    leaq    (%rcx, %rdx, 8), %rcx        # rcx = &C[j][0]

    movq    %r13, %r15
    movq    %rcx, %rsi
    movq    %r9, %rdx
.P2_lv:
    cmpq    $4, %rdx
    jb      .P2_lv_done
    vmovupd (%rsi), %ymm12
    vmovupd (%r15), %ymm13
    vfmadd231pd %ymm10, %ymm12, %ymm13
    vmovupd %ymm13, (%r15)
    addq    $32, %rsi
    addq    $32, %r15
    subq    $4, %rdx
    jmp     .P2_lv
.P2_lv_done:
.P2_ls:
    testq   %rdx, %rdx
    jz      .P2_ls_done
    vmovsd  (%rsi), %xmm12
    vmovsd  (%r15), %xmm13
    vfmadd231sd %xmm10, %xmm12, %xmm13
    vmovsd  %xmm13, (%r15)
    addq    $8, %rsi
    addq    $8, %r15
    decq    %rdx
    jmp     .P2_ls
.P2_ls_done:

    incq    %r12
    jmp     .P2_j
.P2_j_done:

    incq    %rax
    jmp     .P2_i
.P2_done:

    # Restore
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    vzeroupper
    ret

.section .note.GNU-stack,"",@progbits
