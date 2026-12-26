.globl mm2
.type mm2, @function
mm2:
    .cfi_startproc
    # Save callee-saved registers
    pushq   %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    pushq   %rbp
    .cfi_def_cfa_offset 24
    .cfi_offset %rbp, -24
    pushq   %r12
    .cfi_def_cfa_offset 32
    .cfi_offset %r12, -32
    pushq   %r13
    .cfi_def_cfa_offset 40
    .cfi_offset %r13, -40
    pushq   %r14
    .cfi_def_cfa_offset 48
    .cfi_offset %r14, -48
    pushq   %r15
    .cfi_def_cfa_offset 56
    .cfi_offset %r15, -56

    # Arguments (System V AMD64 ABI):
    # RDI = ni, RSI = nj, RDX = nk, RCX = nl
    # XMM0 = alpha, XMM1 = beta
    # Stack (relative to RSP after 6 pushes = 48 bytes offset):
    # [RSP+56] = tmp (8th arg), [RSP+64] = A (9th), [RSP+72] = B (10th),
    # [RSP+80] = C (11th), [RSP+88] = D (12th)

    movq    %rdi, %r14        # ni
    movq    %rsi, %r13        # nj
    movq    %rdx, %r12        # nk
    movq    %rcx, %rbp        # nl

    movq    56(%rsp), %r15    # tmp
    movq    64(%rsp), %rsi    # A
    movq    72(%rsp), %rdi    # B
    movq    80(%rsp), %r8     # C
    movq    88(%rsp), %r9     # D

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd    %xmm0, %ymm8        # alpha
    vbroadcastsd    %xmm1, %ymm9        # beta

    # Save D base pointer
    movq    %r9, %r10           # D_base

    # =====================================================================
    # PHASE 1: tmp = alpha * A * B
    # tmp is ni x nj, A is ni x nk, B is nk x nj
    # =====================================================================

    xorq    %rax, %rax          # i = 0
.L_outer_i:
    cmpq    %r14, %rax
    jge     .L_phase1_done

    # A_row = A + i * nk
    movq    %rax, %rcx
    imulq   %r12, %rcx          # i * nk
    leaq    (%rsi,%rcx,8), %r11 # A_row

    xorq    %rbx, %rbx          # j = 0
.L_outer_j:
    cmpq    %r13, %rbx
    jge     .L_next_i

    vxorpd  %ymm0, %ymm0, %ymm0 # acc = 0

    xorq    %rcx, %rcx          # k = 0
.L_inner_k:
    cmpq    %r12, %rcx
    jge     .L_store_tmp

    # Load A[i][k] and broadcast
    vmovsd  (%r11,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1   # a_vec

    # B_row = B + k * nj
    movq    %rcx, %rdx
    imulq   %r13, %rdx          # k * nj
    leaq    (%rdi,%rdx,8), %rdx # B_row

    vmovupd (%rdx,%rbx,8), %ymm2 # b_vec = B[k][j:j+4]

    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq    %rcx
    jmp     .L_inner_k

.L_store_tmp:
    vmulpd  %ymm8, %ymm0, %ymm0 # acc *= alpha
    vmovupd %ymm0, (%r15,%rbx,8) # tmp[i][j:j+4]

    addq    $4, %rbx            # j += 4
    jmp     .L_outer_j

.L_next_i:
    incq    %rax
    jmp     .L_outer_i

.L_phase1_done:

    # =====================================================================
    # PHASE 2: D = beta * D + tmp * C
    # D is ni x nl, tmp is ni x nj, C is nj x nl
    # =====================================================================

    xorq    %rax, %rax          # i = 0
.L_outer_i2:
    cmpq    %r14, %rax
    jge     .L_done

    # tmp_row = tmp + i * nj
    movq    %rax, %rcx
    imulq   %r13, %rcx          # i * nj
    leaq    (%r15,%rcx,8), %r11 # tmp_row

    # D_row = D_base + i * nl
    movq    %rax, %rcx
    imulq   %rbp, %rcx          # i * nl
    leaq    (%r10,%rcx,8), %rdx # D_row

    xorq    %rbx, %rbx          # j = 0
.L_outer_j2:
    cmpq    %rbp, %rbx          # nl
    jge     .L_next_i2

    vmovupd (%rdx,%rbx,8), %ymm0 # D_val
    vmulpd  %ymm9, %ymm0, %ymm0  # acc = beta * D_val

    xorq    %rcx, %rcx          # k = 0
.L_inner_k2:
    cmpq    %r13, %rcx          # nj
    jge     .L_store_D

    vmovsd  (%r11,%rcx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1   # t_vec

    # C_row = C + k * nl
    movq    %rcx, %rsi
    imulq   %rbp, %rsi          # k * nl
    leaq    (%r8,%rsi,8), %rsi  # C_row

    vmovupd (%rsi,%rbx,8), %ymm2 # c_vec

    vfmadd231pd %ymm1, %ymm2, %ymm0

    incq    %rcx
    jmp     .L_inner_k2

.L_store_D:
    vmovupd %ymm0, (%rdx,%rbx,8) # D[i][j:j+4]

    addq    $4, %rbx            # j += 4
    jmp     .L_outer_j2

.L_next_i2:
    incq    %rax
    jmp     .L_outer_i2

.L_done:
    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    .cfi_endproc
    ret
.size mm2, .-mm2
