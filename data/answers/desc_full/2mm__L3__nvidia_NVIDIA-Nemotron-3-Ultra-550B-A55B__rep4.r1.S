.section .text
.globl mm2
.type mm2, @function
mm2:
    # Prologue: save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load integer/pointer arguments (first 6 in registers, rest on stack)
    movq    %rdi, %r12          # ni
    movq    %rsi, %r13          # nj
    movq    %rdx, %r14          # nk
    movq    %rcx, %r15          # nl
    movq    %r8,  %r10          # tmp
    movq    %r9,  %r11          # A
    movq    56(%rsp), %r8       # B  (7th arg)
    movq    64(%rsp), %r9       # C  (8th arg)
    movq    72(%rsp), %rdi      # D  (9th arg)

    # Save C base pointer on stack (only needed in step 4)
    pushq   %r9

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd  %xmm0, %ymm0          # ymm0 = alpha
    vbroadcastsd  %xmm1, %ymm1          # ymm1 = beta
    vxorpd        %ymm2, %ymm2, %ymm2   # ymm2 = 0.0

    ################################################################
    # Step 1: Zero tmp (ni x nj)
    ################################################################
    xorq    %rax, %rax                  # i = 0
.L_zero_i:
    cmpq    %r12, %rax
    jge     .L_zero_i_end

    # tmp_row = tmp + i * nj * 8
    movq    %rax, %rbx
    imulq   %r13, %rbx
    leaq    (%r10,%rbx,8), %rsi         # rsi = tmp_row

    # vector limit = nj & ~3
    movq    %r13, %r9
    andq    $-4, %r9

    xorq    %rcx, %rcx                  # j = 0
.L_zero_j_vec:
    cmpq    %r9, %rcx
    jge     .L_zero_j_rem

    vmovupd %ymm2, (%rsi,%rcx,8)        # store 4 zeros
    addq    $4, %rcx
    jmp     .L_zero_j_vec

.L_zero_j_rem:
    cmpq    %r13, %rcx
    jge     .L_zero_i_next

    vmovsd  %xmm2, (%rsi,%rcx,8)        # scalar zero
    incq    %rcx
    jmp     .L_zero_j_rem

.L_zero_i_next:
    incq    %rax
    jmp     .L_zero_i

.L_zero_i_end:

    ################################################################
    # Step 2: tmp = A * B   (ni x nk) * (nk x nj) -> (ni x nj)
    # Loop order: i, k, j (vectorized over j)
    ################################################################
    xorq    %rax, %rax                  # i = 0
.L_mul1_i:
    cmpq    %r12, %rax
    jge     .L_mul1_i_end

    # tmp_row = tmp + i * nj * 8
    movq    %rax, %rbx
    imulq   %r13, %rbx
    leaq    (%r10,%rbx,8), %rsi         # rsi = tmp_row

    # A_row_base = A + i * nk * 8
    movq    %rax, %rbx
    imulq   %r14, %rbx
    leaq    (%r11,%rbx,8), %rbp         # rbp = A_row_base

    # vector limit for j
    movq    %r13, %r9
    andq    $-4, %r9

    xorq    %rbx, %rbx                  # k = 0
.L_mul1_k:
    cmpq    %r14, %rbx
    jge     .L_mul1_i_next

    # a = A_row_base[k]
    vmovsd  (%rbp,%rbx,8), %xmm3
    vbroadcastsd %xmm3, %ymm3           # ymm3 = a

    # B_row = B + k * nj * 8
    movq    %rbx, %rdx
    imulq   %r13, %rdx
    leaq    (%r8,%rdx,8), %rdx          # rdx = B_row

    xorq    %rcx, %rcx                  # j = 0
.L_mul1_j_vec:
    cmpq    %r9, %rcx
    jge     .L_mul1_j_rem

    vmovupd (%rdx,%rcx,8), %ymm4        # b_vec = B_row[j:j+4]
    vmovupd (%rsi,%rcx,8), %ymm5        # tmp_vec
    vfmadd231pd %ymm4, %ymm3, %ymm5     # tmp_vec += a * b_vec
    vmovupd %ymm5, (%rsi,%rcx,8)        # store
    addq    $4, %rcx
    jmp     .L_mul1_j_vec

.L_mul1_j_rem:
    cmpq    %r13, %rcx
    jge     .L_mul1_k_next

    vmovsd  (%rdx,%rcx,8), %xmm4        # b
    vmovsd  (%rsi,%rcx,8), %xmm5        # tmp
    vfmadd231sd %xmm4, %xmm3, %xmm5     # tmp += a * b
    vmovsd  %xmm5, (%rsi,%rcx,8)        # store
    incq    %rcx
    jmp     .L_mul1_j_rem

.L_mul1_k_next:
    incq    %rbx
    jmp     .L_mul1_k

.L_mul1_i_next:
    incq    %rax
    jmp     .L_mul1_i

.L_mul1_i_end:

    ################################################################
    # Step 3: D = beta * D   (ni x nl)
    ################################################################
    xorq    %rax, %rax                  # i = 0
.L_scale_i:
    cmpq    %r12, %rax
    jge     .L_scale_i_end

    # D_row = D + i * nl * 8
    movq    %rax, %rbx
    imulq   %r15, %rbx
    leaq    (%rdi,%rbx,8), %rsi         # rsi = D_row

    # vector limit for l
    movq    %r15, %r9
    andq    $-4, %r9

    xorq    %rcx, %rcx                  # l = 0
.L_scale_l_vec:
    cmpq    %r9, %rcx
    jge     .L_scale_l_rem

    vmovupd (%rsi,%rcx,8), %ymm4
    vmulpd  %ymm1, %ymm4, %ymm4         # * beta
    vmovupd %ymm4, (%rsi,%rcx,8)
    addq    $4, %rcx
    jmp     .L_scale_l_vec

.L_scale_l_rem:
    cmpq    %r15, %rcx
    jge     .L_scale_i_next

    vmovsd  (%rsi,%rcx,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vmovsd  %xmm4, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .L_scale_l_rem

.L_scale_i_next:
    incq    %rax
    jmp     .L_scale_i

.L_scale_i_end:

    ################################################################
    # Step 4: D += alpha * tmp * C   (ni x nj) * (nj x nl) -> (ni x nl)
    # Loop order: i, j, l (vectorized over l)
    ################################################################
    # Restore C base pointer
    popq    %r9

    xorq    %rax, %rax                  # i = 0
.L_mul2_i:
    cmpq    %r12, %rax
    jge     .L_mul2_i_end

    # tmp_row = tmp + i * nj * 8
    movq    %rax, %rbx
    imulq   %r13, %rbx
    leaq    (%r10,%rbx,8), %rsi         # rsi = tmp_row

    # D_row = D + i * nl * 8
    movq    %rax, %rbx
    imulq   %r15, %rbx
    leaq    (%rdi,%rbx,8), %r11         # r11 = D_row (reuse r11, A no longer needed)

    # vector limit for l (nl)
    movq    %r15, %r8
    andq    $-4, %r8                    # r8 = nl & ~3

    xorq    %rbx, %rbx                  # j = 0
.L_mul2_j:
    cmpq    %r13, %rbx
    jge     .L_mul2_i_next

    # t = tmp_row[j]
    vmovsd  (%rsi,%rbx,8), %xmm3
    vbroadcastsd %xmm3, %ymm3           # ymm3 = t

    # ymm6 = alpha * t
    vmovapd %ymm0, %ymm6
    vmulpd  %ymm3, %ymm6, %ymm6         # ymm6 = alpha * t

    # C_row = C + j * nl * 8
    movq    %rbx, %rdx
    imulq   %r15, %rdx
    leaq    (%r9,%rdx,8), %rdx          # rdx = C_row

    xorq    %rcx, %rcx                  # l = 0
.L_mul2_l_vec:
    cmpq    %r8, %rcx
    jge     .L_mul2_l_rem

    vmovupd (%rdx,%rcx,8), %ymm4        # c_vec
    vmovupd (%r11,%rcx,8), %ymm5        # d_vec
    vfmadd231pd %ymm4, %ymm6, %ymm5     # d_vec += (alpha*t) * c_vec
    vmovupd %ymm5, (%r11,%rcx,8)        # store
    addq    $4, %rcx
    jmp     .L_mul2_l_vec

.L_mul2_l_rem:
    cmpq    %r15, %rcx
    jge     .L_mul2_j_next

    vmovsd  (%rdx,%rcx,8), %xmm4        # c
    vmovsd  (%r11,%rcx,8), %xmm5        # d
    vfmadd231sd %xmm4, %xmm6, %xmm5     # d += (alpha*t) * c
    vmovsd  %xmm5, (%r11,%rcx,8)        # store
    incq    %rcx
    jmp     .L_mul2_l_rem

.L_mul2_j_next:
    incq    %rbx
    jmp     .L_mul2_j

.L_mul2_i_next:
    incq    %rax
    jmp     .L_mul2_i

.L_mul2_i_end:

    # Epilogue: restore callee-saved registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
