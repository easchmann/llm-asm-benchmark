    .text
    .globl mm2
    .type mm2, @function
    .bss
.Lzero_double:
    .skip 8, 0
    .text

mm2:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r10
    pushq   %r11
    subq    $16, %rsp

    # Save arguments
    movq    %rdi, %r13      # r13 = ni
    movq    %rsi, %r14      # r14 = nj
    movq    %rdx, %r15      # r15 = nk
    movq    %rcx, %rbp      # rbp = nl
    movq    %r9, %r12       # r12 = A
    # r8 = tmp, xmm0 = alpha, xmm1 = beta

    # Load B, C, D from stack
    # Stack layout:
    # rsp+0:  16 bytes padding
    # rsp+16: saved r11
    # rsp+24: saved r10
    # rsp+32: saved r15
    # rsp+40: saved r14
    # rsp+48: saved r13
    # rsp+56: saved r12
    # rsp+64: saved rbp
    # rsp+72: saved rbx
    # rsp+80: B
    # rsp+88: C
    # rsp+96: D
    movq    80(%rsp), %r10  # r10 = B
    movq    88(%rsp), %r11  # r11 = C
    movq    96(%rsp), %r9   # r9 = D

    # Phase 1: tmp = alpha * A * B
    # for i in 0..ni-1:
    #   zero tmp[i][0..nj-1]
    #   for k in 0..nk-1:
    #     s = alpha * A[i][k]
    #     for j in 0..nj-1:
    #       tmp[i][j] += s * B[k][j]

    xorl    %edx, %edx      # i = 0
.Lp1_i:
    cmpq    %r13, %rdx
    jge     .Lp1_done

    # Compute row pointers
    # tmp_row = tmp + i * nj * 8
    movq    %rdx, %rax
    imulq   %r14, %rax
    salq    $3, %rax
    addq    %r8, %rax       # rax = &tmp[i][0]

    # A_row = A + i * nk * 8
    movq    %rdx, %rcx
    imulq   %r15, %rcx
    salq    $3, %rcx
    addq    %r12, %rcx      # rcx = &A[i][0]

    # Zero tmp row i (nj elements)
    movq    %r14, %rbx
    andq    $-4, %rbx       # rbx = nj & -4
    xorl    %r11d, %r11d    # j = 0
.Lp1_zero_v:
    cmpq    %rbx, %r11
    jge     .Lp1_zero_v_done
    vpxor    %ymm15, %ymm15, %ymm15
    vmovups  %ymm15, 0(%rax, %r11, 8)
    addq    $4, %r11
    jmp     .Lp1_zero_v
.Lp1_zero_v_done:
.Lp1_zero_s:
    cmpq    %r14, %r11
    jge     .Lp1_zero_done
    movsd    .Lzero_double, %xmm15
    movsd    %xmm15, 0(%rax, %r11, 8)
    addq    $1, %r11
    jmp     .Lp1_zero_s
.Lp1_zero_done:

    # k loop
    xorl    %r10d, %r10d    # k = 0
.Lp1_k:
    cmpq    %r15, %r10
    jge     .Lp1_k_done

    # s = alpha * A[i][k]
    movsd    0(%rcx, %r10, 8), %xmm2
    vmulpd   %xmm0, %xmm2, %xmm2
    vbroadcastsd %xmm2, %ymm2

    # B_row_k = B + k * nj * 8
    movq    %r10, %rbx
    imulq   %r14, %rbx
    salq    $3, %rbx
    addq    %r10, %rbx      # rbx = &B[k][0]

    # j loop
    movq    %r14, %rcx
    andq    $-4, %rcx       # rcx = nj & -4
    xorl    %ebx, %ebx      # j = 0
.Lp1_j_v:
    cmpq    %rcx, %rbx
    jge     .Lp1_j_v_done
    vmovups  0(%r10, %rbx, 8), %ymm3
    vmulpd   %ymm2, %ymm3, %ymm3
    vaddpd   0(%rax, %rbx, 8), %ymm3, %ymm3
    vmovups  %ymm3, 0(%rax, %rbx, 8)
    addq    $4, %rbx
    jmp     .Lp1_j_v
.Lp1_j_v_done:
.Lp1_j_s:
    cmpq    %r14, %rbx
    jge     .Lp1_j_done
    movsd    0(%r10, %rbx, 8), %xmm3
    vmulpd   %xmm2, %xmm3, %xmm3
    vaddsd   0(%rax, %rbx, 8), %xmm3, %xmm3
    movsd    %xmm3, 0(%rax, %rbx, 8)
    addq    $1, %rbx
    jmp     .Lp1_j_s
.Lp1_j_done:

    addq    $1, %r10
    jmp     .Lp1_k
.Lp1_k_done:

    addq    $1, %rdx
    jmp     .Lp1_i
.Lp1_done:

    # Phase 2: D = beta * D + tmp * C
    # for i in 0..ni-1:
    #   D[i][0..nl-1] *= beta
    #   for j in 0..nj-1:
    #     s = tmp[i][j]
    #     for l in 0..nl-1:
    #       D[i][l] += s * C[j][l]

    xorl    %edx, %edx      # i = 0
.Lp2_i:
    cmpq    %r13, %rdx
    jge     .Lp2_done

    # D_row = D + i * nl * 8
    movq    %rdx, %rax
    imulq   %rbp, %rax
    salq    $3, %rax
    addq    %r9, %rax       # rax = &D[i][0]

    # tmp_row = tmp + i * nj * 8
    movq    %rdx, %rcx
    imulq   %r14, %rcx
    salq    $3, %rcx
    addq    %r8, %rcx       # rcx = &tmp[i][0]

    # Scale D row by beta
    movq    %rbp, %rbx
    andq    $-4, %rbx       # rbx = nl & -4
    xorl    %r11d, %r11d    # l = 0
    vbroadcastsd %xmm1, %ymm2
.Lp2_scale_v:
    cmpq    %rbx, %r11
    jge     .Lp2_scale_v_done
    vmulpd   %ymm2, 0(%rax, %r11, 8), %ymm3
    vmovups  %ymm3, 0(%rax, %r11, 8)
    addq    $4, %r11
    jmp     .Lp2_scale_v
.Lp2_scale_v_done:
.Lp2_scale_s:
    cmpq    %rbp, %r11
    jge     .Lp2_scale_done
    vmulsd   %xmm1, 0(%rax, %r11, 8), %xmm3
    movsd    %xmm3, 0(%rax, %r11, 8)
    addq    $1, %r11
    jmp     .Lp2_scale_s
.Lp2_scale_done:

    # j loop
    xorl    %r10d, %r10d    # j = 0
.Lp2_j:
    cmpq    %r14, %r10
    jge     .Lp2_j_done

    # s = tmp[i][j]
    movsd    0(%rcx, %r10, 8), %xmm2
    vbroadcastsd %xmm2, %ymm2

    # C_row_j = C + j * nl * 8
    movq    %r10, %rbx
    imulq   %rbp, %rbx
    salq    $3, %rbx
    addq    %r11, %rbx      # rbx = &C[j][0]

    # l loop
    movq    %rbp, %rcx
    andq    $-4, %rcx       # rcx = nl & -4
    xorl    %r13d, %r13d    # l = 0
.Lp2_l_v:
    cmpq    %rcx, %r13
    jge     .Lp2_l_v_done
    vmovups  0(%r11, %r13, 8), %ymm3
    vmulpd   %ymm2, %ymm3, %ymm3
    vaddpd   0(%rax, %r13, 8), %ymm3, %ymm3
    vmovups  %ymm3, 0(%rax, %r13, 8)
    addq    $4, %r13
    jmp     .Lp2_l_v
.Lp2_l_v_done:
.Lp2_l_s:
    cmpq    %rbp, %r13
    jge     .Lp2_l_done
    movsd    0(%r11, %r13, 8), %xmm3
    vmulpd   %xmm2, %xmm3, %xmm3
    vaddsd   0(%rax, %r13, 8), %xmm3, %xmm3
    movsd    %xmm3, 0(%rax, %r13, 8)
    addq    $1, %r13
    jmp     .Lp2_l_s
.Lp2_l_done:

    addq    $1, %r10
    jmp     .Lp2_j
.Lp2_j_done:

    addq    $1, %rdx
    jmp     .Lp2_i
.Lp2_done:

    # Epilogue
    vzeroupper
    addq    $16, %rsp
    popq    %r11
    popq    %r10
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size mm2, .-mm2
