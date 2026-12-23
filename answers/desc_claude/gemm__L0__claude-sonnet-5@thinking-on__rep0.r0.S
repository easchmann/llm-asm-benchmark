.globl gemm
.type gemm, @function

gemm:
    # Arguments:
    #   rdi = ni, rsi = nj, rdx = nk
    #   xmm0 = alpha, xmm1 = beta
    #   rcx = C, r8 = A, r9 = B

    push    rbx
    push    rbp
    push    r12
    push    r13
    push    r14
    push    r15

    mov     r12, rdi        # r12 = ni
    mov     r13, rsi        # r13 = nj
    mov     r14, rdx        # r14 = nk
    mov     r15, rcx        # r15 = rowC pointer, starts at C
    mov     rbx, r8         # rbx = rowA pointer, starts at A
    mov     rbp, r9         # rbp = B base pointer (constant)

    mov     r10, r12        # r10 = i counter (down from ni)

.outer_loop:
    test    r10, r10
    jz      .outer_done

    # ---- C[row][j] *= beta  for j in [0, nj) ----
    vbroadcastsd ymm2, xmm1
    mov     rcx, r13        # j count
    mov     rsi, r15        # pointer into current row

.beta_vec_loop:
    cmp     rcx, 4
    jl      .beta_tail_loop
    vmovupd ymm3, [rsi]
    vmulpd  ymm3, ymm3, ymm2
    vmovupd [rsi], ymm3
    add     rsi, 32
    sub     rcx, 4
    jmp     .beta_vec_loop

.beta_tail_loop:
    test    rcx, rcx
    jz      .beta_done
    vmovsd  xmm3, [rsi]
    vmulsd  xmm3, xmm3, xmm1
    vmovsd  [rsi], xmm3
    add     rsi, 8
    dec     rcx
    jnz     .beta_tail_loop

.beta_done:

    # ---- k loop ----
    mov     r8, r14         # k counter = nk
    mov     r9, rbx         # a-element pointer = &A[i*nk]
    mov     rax, rbp        # b-row pointer = &B[0*nj]

.k_loop:
    test    r8, r8
    jz      .k_done

    vmovsd  xmm4, [r9]          # a_val
    vmulsd  xmm5, xmm4, xmm0    # alpha_a = alpha * a_val
    vbroadcastsd ymm6, xmm5     # broadcast alpha_a

    mov     rcx, r13            # j count = nj
    mov     rdi, r15            # c-row pointer copy
    mov     rdx, rax            # b-row pointer copy (current k row)

.j_vec_loop:
    cmp     rcx, 4
    jl      .j_tail_loop
    vmovupd ymm7, [rdi]         # load C
    vmovupd ymm3, [rdx]         # load B
    vmulpd  ymm3, ymm3, ymm6    # B * alpha_a
    vaddpd  ymm7, ymm7, ymm3    # C += alpha_a * B
    vmovupd [rdi], ymm7
    add     rdi, 32
    add     rdx, 32
    sub     rcx, 4
    jmp     .j_vec_loop

.j_tail_loop:
    test    rcx, rcx
    jz      .j_done
    vmovsd  xmm7, [rdi]
    vmovsd  xmm3, [rdx]
    vmulsd  xmm3, xmm3, xmm5
    vaddsd  xmm7, xmm7, xmm3
    vmovsd  [rdi], xmm7
    add     rdi, 8
    add     rdx, 8
    dec     rcx
    jnz     .j_tail_loop

.j_done:
    add     r9, 8                   # next k: a-element pointer += 1
    lea     rax, [rax + r13*8]      # next k: b-row pointer += nj doubles
    dec     r8
    jmp     .k_loop

.k_done:
    lea     r15, [r15 + r13*8]      # rowC += nj doubles
    lea     rbx, [rbx + r14*8]      # rowA += nk doubles
    dec     r10
    jmp     .outer_loop

.outer_done:
    pop     r15
    pop     r14
    pop     r13
    pop     r12
    pop     rbp
    pop     rbx
    ret

.size gemm, .-gemm
