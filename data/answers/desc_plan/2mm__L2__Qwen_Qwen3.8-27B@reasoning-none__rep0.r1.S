# mm2: D = alpha * A * B * C + beta * D
# A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj (scratch)
# All row-major.
#
# System V ABI:
# rdi=ni, rsi=nj, rdx=nk, rcx=nl
# r8=alpha (double), r9=beta (double)
# [rsp+8]=tmp, [rsp+16]=A, [rsp+24]=B, [rsp+32]=C, [rsp+40]=D

    .text
    .globl mm2
    .type mm2, @function

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    # Allocate space for alpha and beta (16 bytes)
    subq    $16, %rsp

    # Save alpha and beta to stack
    # alpha was in r8, beta in r9 at entry
    # But we need to load them before overwriting r8/r9
    # Let's load them now
    movsd   -24(%rbp), %xmm0   # alpha from r8
    movsd   -32(%rbp), %xmm1   # beta from r9
    movsd   %xmm0, 0(%rsp)     # save alpha at [rsp]
    movsd   %xmm1, 8(%rsp)     # save beta at [rsp+8]

    # Load pointers from stack args
    # After push rbp and 5 pushes, rbp = original rsp
    # Original stack args: [rbp] = tmp, [rbp+8] = A, [rbp+16] = B, [rbp+24] = C, [rbp+32] = D
    movq    0(%rbp), %rbx     # tmp
    movq    8(%rbp), %r12     # A
    movq    16(%rbp), %r13    # B
    movq    24(%rbp), %r14    # C
    movq    32(%rbp), %r15    # D

    # Sizes
    movq    %rdi, %r8         # ni
    movq    %rsi, %r9         # nj
    movq    %rdx, %r10        # nk
    movq    %rcx, %r11        # nl

    # ============================================================
    # Phase 1: Compute tmp = alpha * A * B
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    # ============================================================

    # i loop: i = 0 .. ni-1
    xorq    %rax, %rax         # i = 0
.L1_i_start:
    cmpq    %r8, %rax
    jge     .L1_done

    # Compute base pointers for this row i
    # tmp_row = tmp + i * nj
    movq    %rax, %rdx
    imulq   %r9, %rdx
    leaq    (%rbx,%rdx,8), %rdx  # rdx = &tmp[i][0]

    # A_row = A + i * nk
    movq    %rax, %rcx
    imulq   %r10, %rcx
    leaq    (%r12,%rcx,8), %rcx  # rcx = &A[i][0]

    # Zero out tmp row i (nj doubles)
    xorq    %rsi, %rsi         # j counter
.L1_zero_j:
    cmpq    %r9, %rsi
    jge     .L1_zero_done
    # Zero 4 at a time using zeroing of ymm
    cmpq    $4, %r9
    jl      .L1_zero_scalar
    cmpq    %rsi, %r9
    jge     .L1_zero_scalar
    # Check if we can do 4
    movq    %r9, %r11
    subq    %rsi, %r11
    cmpq    $4, %r11
    jl      .L1_zero_scalar
    xorps   %xmm0, %xmm0
    vzeroall                        # or use vmovapd with zero
    # Actually, let's use a simpler approach: store zeros
    movhps  $0, (%rdx,%rsi,8)
    movhps  $0, 4(%rdx,%rsi,8)
    movhps  $0, 8(%rdx,%rsi,8)
    movhps  $0, 12(%rdx,%rsi,8)
    addq    $4, %rsi
    jmp     .L1_zero_j
.L1_zero_scalar:
    testl   $3, %esi
    jz      .L1_zero_done
    movsd   $0, (%rdx,%rsi,8)
    addq    $1, %rsi
    testl   $2, %esi
    jz      .L1_zero_done
    movsd   $0, (%rdx,%rsi,8)
    addq    $1, %rsi
    testl   $1, %esi
    jz      .L1_zero_done
    movsd   $0, (%rdx,%rsi,8)
.L1_zero_done:

    # k loop: k = 0 .. nk-1
    xorq    %rcx, %rcx         # k = 0
.L1_k_start:
    cmpq    %r10, %rcx
    jge     .L1_k_done

    # a = A[i][k]
    movsd   (%rcx,%rcx,0), %xmm0   # placeholder, will fix
    # Actually: a = *(A_row + k)
    movsd   (%r12,%rax,8), %xmm0   # wrong, need A[i][k]
    # A[i][k] is at A + i*nk + k
    movq    %rax, %r11
    imulq   %r10, %r11
    leaq    (%r12,%r11,8), %r11
    movsd   (%r11,%rcx,8), %xmm0   # a = A[i][k]
    vbroadcastsd %xmm0, %ymm0      # broadcast a

    # j vector loop: j = 0, 4, 8, ... < nj
    xorq    %rdx, %rdx         # j = 0
.L1_j_vec:
    cmpq    $4, %r9
    jl      .L1_j_tail_all
    movq    %r9, %r11
    subq    %rdx, %r11
    cmpq    $4, %r11
    jl      .L1_j_tail

    # Load B[k][j..j+3]: B + k*nj*8 + j*8
    movq    %rcx, %r11
    imulq   %r9, %r11
    leaq    (%r13,%r11,8), %r11
    vmovupd (%r11,%rdx,8), %ymm1

    vmulpd  %ymm0, %ymm1
    vaddpd  %ymm1, (%rbx,%rdx,8), %ymm1
    vmovupd %ymm1, (%rbx,%rdx,8)

    addq    $4, %rdx
    jmp     .L1_j_vec

.L1_j_tail:
    # Handle remaining elements
.L1_j_tail_all:
    testl   $3, %edx
    jz      .L1_k_next
    movq    %rcx, %r11
    imulq   %r9, %r11
    leaq    (%r13,%r11,8), %r11
    movsd   (%r11,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, (%rbx,%rdx,8), %xmm1
    movsd   %xmm1, (%rbx,%rdx,8)
    addq    $1, %rdx
    testl   $2, %edx
    jz      .L1_k_next
    movq    %rcx, %r11
    imulq   %r9, %r11
    leaq    (%r13,%r11,8), %r11
    movsd   (%r11,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, (%rbx,%rdx,8), %xmm1
    movsd   %xmm1, (%rbx,%rdx,8)
    addq    $1, %rdx
    testl   $1, %edx
    jz      .L1_k_next
    movq    %rcx, %r11
    imulq   %r9, %r11
    leaq    (%r13,%r11,8), %r11
    movsd   (%r11,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm1, (%rbx,%rdx,8), %xmm1
    movsd   %xmm1, (%rbx,%rdx,8)
.L1_k_next:
    addq    $1, %rcx
    jmp     .L1_k_start
.L1_k_done:

    # Apply alpha to this row of tmp
    # Load alpha from stack
    movsd   0(%rsp), %xmm0
    vbroadcastsd %xmm0, %ymm0

    xorq    %rdx, %rdx         # j = 0
.L1_alpha_vec:
    cmpq    $4, %r9
    jl      .L1_alpha_tail_all
    movq    %r9, %r11
    subq    %rdx, %r11
    cmpq    $4, %r11
    jl      .L1_alpha_tail

    vmovupd (%rbx,%rdx,8), %ymm1
    vmulpd  %ymm0, %ymm1
    vmovupd %ymm1, (%rbx,%rdx,8)
    addq    $4, %rdx
    jmp     .L1_alpha_vec
.L1_alpha_tail:
.L1_alpha_tail_all:
    testl   $3, %edx
    jz      .L1_i_next
    vmulsd  %xmm0, (%rbx,%rdx,8), %xmm1
    movsd   %xmm1, (%rbx,%rdx,8)
    addq    $1, %rdx
    testl   $2, %edx
    jz      .L1_i_next
    vmulsd  %xmm0, (%rbx,%rdx,8), %xmm1
    movsd   %xmm1, (%rbx,%rdx,8)
    addq    $1, %rdx
    testl   $1, %edx
    jz      .L1_i_next
    vmulsd  %xmm0, (%rbx,%rdx,8), %xmm1
    movsd   %xmm1, (%rbx,%rdx,8)
.L1_i_next:
    addq    $1, %rax
    jmp     .L1_i_start
.L1_done:

    # ============================================================
    # Phase 2: D = tmp * C + beta * D
    # D[i][l] = sum_j tmp[i][j] * C[j][l] + beta * D[i][l]
    # ============================================================

    # i loop: i = 0 .. ni-1
    xorq    %rax, %rax         # i = 0
.L2_i_start:
    cmpq    %r8, %rax
    jge     .L2_done

    # Load beta
    movsd   8(%rsp), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # l_block loop: l = 0, 4, 8, ... < nl
    xorq    %rdx, %rdx         # l_block_start = 0
.L2_lblock_start:
    cmpq    $4, %r11
    jl      .L2_lblock_tail_all
    movq    %r11, %r10
    subq    %rdx, %r10
    cmpq    $4, %r10
    jl      .L2_lblock_tail

    # acc = beta * D[i][l..l+3]
    movq    %rax, %r10
    imulq   %r11, %r10
    leaq    (%r15,%r10,8), %r10  # r10 = &D[i][0]
    vmovupd (%r10,%rdx,8), %ymm1
    vmulpd  %ymm0, %ymm1          # acc = beta * D[i][l..l+3]

    # j loop: j = 0 .. nj-1
    xorq    %rcx, %rcx         # j = 0
.L2_j_start:
    cmpq    %r9, %rcx
    jge     .L2_j_done

    # t = tmp[i][j]
    movq    %rax, %r10
    imulq   %r9, %r10
    leaq    (%rbx,%r10,8), %r10
    movsd   (%r10,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm2

    # Load C[j][l..l+3]: C + j*nl*8 + l*8
    movq    %rcx, %r10
    imulq   %r11, %r10
    leaq    (%r14,%r10,8), %r10
    vmovupd (%r10,%rdx,8), %ymm3

    vmulpd  %ymm2, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1

    addq    $1, %rcx
    jmp     .L2_j_start
.L2_j_done:

    # Store acc back to D[i][l..l+3]
    movq    %rax, %r10
    imulq   %r11, %r10
    leaq    (%r15,%r10,8), %r10
    vmovupd %ymm1, (%r10,%rdx,8)

    addq    $4, %rdx
    jmp     .L2_lblock_start
.L2_lblock_tail:
.L2_lblock_tail_all:
    # Handle remaining l elements (1-3)
    testl   $3, %edx
    jz      .L2_i_next
    # l = rdx, one element
    movq    %rax, %r10
    imulq   %r11, %r10
    leaq    (%r15,%r10,8), %r10
    movsd   (%r10,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1  # acc = beta * D[i][l]

    xorq    %rcx, %rcx
.L2_tail_j:
    cmpq    %r9, %rcx
    jge     .L2_tail_j_done
    movq    %rax, %r10
    imulq   %r9, %r10
    leaq    (%rbx,%r10,8), %r10
    movsd   (%r10,%rcx,8), %xmm2
    movq    %rcx, %r10
    imulq   %r11, %r10
    leaq    (%r14,%r10,8), %r10
    movsd   (%r10,%rdx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    addq    $1, %rcx
    jmp     .L2_tail_j
.L2_tail_j_done:
    movq    %rax, %r10
    imulq   %r11, %r10
    leaq    (%r15,%r10,8), %r10
    movsd   %xmm1, (%r10,%rdx,8)
    addq    $1, %rdx
    testl   $2, %edx
    jz      .L2_i_next
    # l = rdx, second element
    movq    %rax, %r10
    imulq   %r11, %r10
    leaq    (%r15,%r10,8), %r10
    movsd   (%r10,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    xorq    %rcx, %rcx
.L2_tail_j2:
    cmpq    %r9, %rcx
    jge     .L2_tail_j2_done
    movq    %rax, %r10
    imulq   %r9, %r10
    leaq    (%rbx,%r10,8), %r10
    movsd   (%r10,%rcx,8), %xmm2
    movq    %rcx, %r10
    imulq   %r11, %r10
    leaq    (%r14,%r10,8), %r10
    movsd   (%r10,%rdx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    addq    $1, %rcx
    jmp     .L2_tail_j2
.L2_tail_j2_done:
    movq    %rax, %r10
    imulq   %r11, %r10
    leaq    (%r15,%r10,8), %r10
    movsd   %xmm1, (%r10,%rdx,8)
    addq    $1, %rdx
    testl   $1, %edx
    jz      .L2_i_next
    # l = rdx, third element
    movq    %rax, %r10
    imulq   %r11, %r10
    leaq    (%r15,%r10,8), %r10
    movsd   (%r10,%rdx,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    xorq    %rcx, %rcx
.L2_tail_j3:
    cmpq    %r9, %rcx
    jge     .L2_tail_j3_done
    movq    %rax, %r10
    imulq   %r9, %r10
    leaq    (%rbx,%r10,8), %r10
    movsd   (%r10,%rcx,8), %xmm2
    movq    %rcx, %r10
    imulq   %r11, %r10
    leaq    (%r14,%r10,8), %r10
    movsd   (%r10,%rdx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    addq    $1, %rcx
    jmp     .L2_tail_j3
.L2_tail_j3_done:
    movq    %rax, %r10
    imulq   %r11, %r10
    leaq    (%r15,%r10,8), %r10
    movsd   %xmm1, (%r10,%rdx,8)
.L2_i_next:
    addq    $1, %rax
    jmp     .L2_i_start
.L2_done:

    # Epilogue
    addq    $16, %rsp
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size mm2, .-mm2
