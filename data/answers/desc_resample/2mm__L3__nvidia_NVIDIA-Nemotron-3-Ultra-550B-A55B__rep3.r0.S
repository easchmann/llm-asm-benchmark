.section .text
.globl mm2
.type mm2, @function
mm2:
    # Load stack arguments (B, C, D) before pushing callee-saved registers
    mov     8(%rsp), %r10        # B
    mov     16(%rsp), %r11       # C
    mov     24(%rsp), %rax       # D

    # Save callee-saved registers
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Move arguments to dedicated registers
    mov     %rdi, %rbx           # ni
    mov     %rsi, %rbp           # nj
    mov     %rdx, %r12           # nk
    mov     %rcx, %r13           # nl
    mov     %r8,  %r14           # tmp
    mov     %r9,  %r15           # A
    # r10 = B, r11 = C, rax = D already set
    movapd  %xmm0, %xmm2         # alpha
    movapd  %xmm1, %xmm3         # beta

    # Broadcast beta to ymm3 for vector scaling
    vbroadcastsd %xmm3, %ymm3

    # ------------------------------------------------------------
    # 1. Zero tmp (ni x nj)
    # ------------------------------------------------------------
    test    %rbx, %rbx
    jz      .end_zero_tmp
    xor     %r8, %r8             # i = 0
.zero_i_loop:
    mov     %r8, %r9
    imul    %rbp, %r9            # r9 = i * nj
    add     %r14, %r9            # r9 = tmp + i*nj
    xor     %rsi, %rsi           # j = 0
    mov     %rbp, %rdx
    and     $~3, %rdx            # rdx = nj & ~3
    vxorpd  %ymm0, %ymm0, %ymm0
.zero_j_vec:
    cmp     %rdx, %rsi
    jge     .zero_j_scalar
    vmovupd %ymm0, (%r9, %rsi, 8)
    add     $4, %rsi
    jmp     .zero_j_vec
.zero_j_scalar:
    cmp     %rbp, %rsi
    jge     .zero_i_next
    movq    $0, (%r9, %rsi, 8)
    inc     %rsi
    jmp     .zero_j_scalar
.zero_i_next:
    inc     %r8
    cmp     %rbx, %r8
    jl      .zero_i_loop
.end_zero_tmp:

    # ------------------------------------------------------------
    # 2. tmp = alpha * A * B   (outer product over k)
    # ------------------------------------------------------------
    xor     %rdi, %rdi           # k = 0
.k_loop:
    cmp     %r12, %rdi
    jge     .end_k_loop

    # B_row = B + k * nj
    mov     %rdi, %r8
    imul    %rbp, %r8
    add     %r10, %r8            # r8 = B_row

    xor     %rsi, %rsi           # i = 0
.i_loop:
    cmp     %rbx, %rsi
    jge     .end_i_loop

    # A_row = A + i * nk
    mov     %rsi, %r9
    imul    %r12, %r9
    add     %r15, %r9            # r9 = A_row
    # a_ik = A_row[k]
    vmovsd  (%r9, %rdi, 8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4   # multiply by alpha
    vbroadcastsd %xmm4, %ymm4

    # tmp_row = tmp + i * nj
    mov     %rsi, %rcx
    imul    %rbp, %rcx
    add     %r14, %rcx           # rcx = tmp_row

    # Vector loop over j
    xor     %rdx, %rdx           # j = 0
    mov     %rbp, %r9
    and     $~3, %r9             # r9 = nj & ~3
.j_vec_loop:
    cmp     %r9, %rdx
    jge     .j_scalar_loop
    vmovupd (%r8, %rdx, 8), %ymm0        # load B_row[j]
    vmovupd (%rcx, %rdx, 8), %ymm1       # load tmp_row[j]
    vmulpd  %ymm4, %ymm0, %ymm0          # ymm0 = a_ik_alpha * B_row[j]
    vaddpd  %ymm0, %ymm1, %ymm1          # ymm1 += ymm0
    vmovupd %ymm1, (%rcx, %rdx, 8)       # store
    add     $4, %rdx
    jmp     .j_vec_loop
.j_scalar_loop:
    cmp     %rbp, %rdx
    jge     .end_j_loop
    vmovsd  (%r8, %rdx, 8), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vaddsd  (%rcx, %rdx, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx, %rdx, 8)
    inc     %rdx
    jmp     .j_scalar_loop
.end_j_loop:

    inc     %rsi
    jmp     .i_loop
.end_i_loop:

    inc     %rdi
    jmp     .k_loop
.end_k_loop:

    # ------------------------------------------------------------
    # 3. Scale D by beta (D = beta * D)
    # ------------------------------------------------------------
    test    %rbx, %rbx
    jz      .end_scale_D
    xor     %rdi, %rdi           # i = 0
.scale_i_loop:
    cmp     %rbx, %rdi
    jge     .end_scale_i
    mov     %rdi, %r8
    imul    %r13, %r8
    add     %rax, %r8            # r8 = D_row
    xor     %rsi, %rsi           # l = 0
    mov     %r13, %rdx
    and     $~3, %rdx            # rdx = nl & ~3
.scale_l_vec:
    cmp     %rdx, %rsi
    jge     .scale_l_scalar
    vmovupd (%r8, %rsi, 8), %ymm0
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd %ymm0, (%r8, %rsi, 8)
    add     $4, %rsi
    jmp     .scale_l_vec
.scale_l_scalar:
    cmp     %r13, %rsi
    jge     .scale_i_next
    vmovsd  (%r8, %rsi, 8), %xmm0
    vmulsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8, %rsi, 8)
    inc     %rsi
    jmp     .scale_l_scalar
.scale_i_next:
    inc     %rdi
    jmp     .scale_i_loop
.end_scale_i:
.end_scale_D:

    # ------------------------------------------------------------
    # 4. D += tmp * C   (outer product over j)
    # ------------------------------------------------------------
    test    %rbp, %rbp
    jz      .end_accum
    xor     %rdi, %rdi           # j = 0
.j_loop:
    cmp     %rbp, %rdi
    jge     .end_j_loop

    # C_row = C + j * nl
    mov     %rdi, %r8
    imul    %r13, %r8
    add     %r11, %r8            # r8 = C_row

    xor     %rsi, %rsi           # i = 0
.i_loop2:
    cmp     %rbx, %rsi
    jge     .end_i_loop2

    # tmp_ij = tmp[i * nj + j]
    mov     %rsi, %r9
    imul    %rbp, %r9
    add     %rdi, %r9            # r9 = i*nj + j
    vmovsd  (%r14, %r9, 8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # D_row = D + i * nl
    mov     %rsi, %rcx
    imul    %r13, %rcx
    add     %rax, %rcx           # rcx = D_row

    # Vector loop over l
    xor     %rdx, %rdx           # l = 0
    mov     %r13, %r9
    and     $~3, %r9             # r9 = nl & ~3
.l_vec_loop:
    cmp     %r9, %rdx
    jge     .l_scalar_loop
    vmovupd (%r8, %rdx, 8), %ymm0        # load C_row[l]
    vmovupd (%rcx, %rdx, 8), %ymm1       # load D_row[l]
    vmulpd  %ymm4, %ymm0, %ymm0          # ymm0 = tmp_ij * C_row[l]
    vaddpd  %ymm0, %ymm1, %ymm1          # ymm1 += ymm0
    vmovupd %ymm1, (%rcx, %rdx, 8)       # store
    add     $4, %rdx
    jmp     .l_vec_loop
.l_scalar_loop:
    cmp     %r13, %rdx
    jge     .end_l_loop
    vmovsd  (%r8, %rdx, 8), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vaddsd  (%rcx, %rdx, 8), %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx, %rdx, 8)
    inc     %rdx
    jmp     .l_scalar_loop
.end_l_loop:

    inc     %rsi
    jmp     .i_loop2
.end_i_loop2:

    inc     %rdi
    jmp     .j_loop
.end_j_loop:
.end_accum:

    # ------------------------------------------------------------
    # Restore callee-saved registers and return
    # ------------------------------------------------------------
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.size mm2, .-mm2
