.globl gemm
.type gemm, @function

gemm:
    # Arguments:
    #   rdi = ni, rsi = nj, rdx = nk
    #   xmm0 = alpha, xmm1 = beta
    #   rcx = C, r8 = A, r9 = B

    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12        # r12 = ni
    mov     %rsi, %r13        # r13 = nj
    mov     %rdx, %r14        # r14 = nk
    mov     %rcx, %r15        # r15 = rowC pointer, starts at C
    mov     %r8, %rbx         # rbx = rowA pointer, starts at A
    mov     %r9, %rbp         # rbp = B base pointer (constant)

    mov     %r12, %r10        # r10 = i counter (down from ni)

.outer_loop:
    test    %r10, %r10
    jz      .outer_done

    # ---- C[row][j] *= beta  for j in [0, nj) ----
    vbroadcastsd %xmm1, %ymm2
    mov     %r13, %rcx        # j count
    mov     %r15, %rsi        # pointer into current row

.beta_vec_loop:
    cmp     $4, %rcx
    jl      .beta_tail_loop
    vmovupd (%rsi), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi)
    add     $32, %rsi
    sub     $4, %rcx
    jmp     .beta_vec_loop

.beta_tail_loop:
    test    %rcx, %rcx
    jz      .beta_done
    vmovsd  (%rsi), %xmm3
    vmulsd  %xmm1, %xmm3, %xmm3
    vmovsd  %xmm3, (%rsi)
    add     $8, %rsi
    dec     %rcx
    jnz     .beta_tail_loop

.beta_done:

    # ---- k loop ----
    mov     %r14, %r8         # k counter = nk
    mov     %rbx, %r9         # a-element pointer = &A[i*nk]
    mov     %rbp, %rax        # b-row pointer = &B[0*nj]

.k_loop:
    test    %r8, %r8
    jz      .k_done

    vmovsd  (%r9), %xmm4        # a_val
    vmulsd  %xmm0, %xmm4, %xmm5 # alpha_a = alpha * a_val
    vbroadcastsd %xmm5, %ymm6   # broadcast alpha_a

    mov     %r13, %rcx          # j count = nj
    mov     %r15, %rdi          # c-row pointer copy
    mov     %rax, %rdx          # b-row pointer copy (current k row)

.j_vec_loop:
    cmp     $4, %rcx
    jl      .j_tail_loop
    vmovupd (%rdi), %ymm7       # load C
    vmovupd (%rdx), %ymm3       # load B
    vmulpd  %ymm6, %ymm3, %ymm3 # B * alpha_a
    vaddpd  %ymm3, %ymm7, %ymm7 # C += alpha_a * B
    vmovupd %ymm7, (%rdi)
    add     $32, %rdi
    add     $32, %rdx
    sub     $4, %rcx
    jmp     .j_vec_loop

.j_tail_loop:
    test    %rcx, %rcx
    jz      .j_done
    vmovsd  (%rdi), %xmm7
    vmovsd  (%rdx), %xmm3
    vmulsd  %xmm5, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm7, %xmm7
    vmovsd  %xmm7, (%rdi)
    add     $8, %rdi
    add     $8, %rdx
    dec     %rcx
    jnz     .j_tail_loop

.j_done:
    add     $8, %r9                   # next k: a-element pointer += 1
    lea     (%rax, %r13, 8), %rax     # next k: b-row pointer += nj doubles
    dec     %r8
    jmp     .k_loop

.k_done:
    lea     (%r15, %r13, 8), %r15     # rowC += nj doubles
    lea     (%rbx, %r14, 8), %rbx     # rowA += nk doubles
    dec     %r10
    jmp     .outer_loop

.outer_done:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size gemm, .-gemm
