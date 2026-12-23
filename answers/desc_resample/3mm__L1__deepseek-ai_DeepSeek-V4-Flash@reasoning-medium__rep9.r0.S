.globl mm3
.text

.macro zero_mat ptr, rows, cols
    mov \ptr, %rdi
    mov \rows, %rsi
    mov \cols, %rdx
    test %rsi, %rsi
    jle .Lzero\@_done
    xorl %r8d, %r8d
.Lzero\@_outer:
    mov %rdx, %rax
    imul %r8, %rax
    leaq (%rdi, %rax, 8), %r10
    xorl %r9d, %r9d
.Lzero\@_inner:
    cmp %rdx, %r9
    jge .Lzero\@_next_i
    mov %rdx, %rcx
    sub %r9, %rcx
    cmp $4, %rcx
    jl .Lzero\@_scalar
    vxorpd %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r10, %r9, 8)
    add $4, %r9
    jmp .Lzero\@_inner
.Lzero\@_scalar:
    vxorpd %xmm0, %xmm0, %xmm0
    movsd %xmm0, (%r10, %r9, 8)
    inc %r9
    jmp .Lzero\@_inner
.Lzero\@_next_i:
    inc %r8
    cmp %rsi, %r8
    jl .Lzero\@_outer
.Lzero\@_done:
.endm

mm3:
    push %rbp
    mov %rsp, %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    subq $112, %rsp

    mov %rdi, -16(%rbp)     # ni
    mov %rsi, -24(%rbp)     # nj
    mov %rdx, -32(%rbp)     # nk
    mov %rcx, -40(%rbp)     # nl
    mov %r8,  -48(%rbp)     # nm
    mov %r9,  -56(%rbp)     # E
    mov 16(%rbp), %rax
    mov %rax, -64(%rbp)     # A
    mov 24(%rbp), %rax
    mov %rax, -72(%rbp)     # B
    mov 32(%rbp), %rax
    mov %rax, -80(%rbp)     # F
    mov 40(%rbp), %rax
    mov %rax, -88(%rbp)     # C
    mov 48(%rbp), %rax
    mov %rax, -96(%rbp)     # D
    mov 56(%rbp), %rax
    mov %rax, -104(%rbp)    # G

    # load dims for E = A*B
    mov -16(%rbp), %r12     # ni
    mov -24(%rbp), %r13     # nj
    mov -32(%rbp), %r14     # nk

    # zero E
    zero_mat -56(%rbp), %r12, %r13

    # E = A * B
    mov -64(%rbp), %r15     # A_base
    mov -56(%rbp), %rbx     # E_base
    xorl %r8d, %r8d         # i = 0
.L_E_i:
    cmp %r12, %r8
    jge .L_E_i_end
    mov %r8, %rax
    imul %r14, %rax         # i * nk
    leaq (%r15, %rax, 8), %r10   # A_row
    mov %r8, %rax
    imul %r13, %rax         # i * nj
    leaq (%rbx, %rax, 8), %r11   # E_row
    xorl %r9d, %r9d         # k = 0
.L_E_k:
    cmp %r14, %r9
    jge .L_E_k_end
    movsd (%r10, %r9, 8), %xmm0
    vbroadcastsd %ymm1, %xmm0
    mov -72(%rbp), %rdx     # B_base
    mov %r9, %rax
    imul %r13, %rax         # k * nj
    leaq (%rdx, %rax, 8), %rcx   # B_row
    xorl %eax, %eax         # j = 0
    mov %r13, %rsi
    and $~3, %rsi           # nj rounded down to multiple of 4
.L_E_j_quad:
    cmp %rsi, %rax
    jge .L_E_j_scalar
    vmovupd (%rcx, %rax, 8), %ymm2
    vmovupd (%r11, %rax, 8), %ymm3
    vmulpd %ymm2, %ymm1, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r11, %rax, 8)
    add $4, %rax
    jmp .L_E_j_quad
.L_E_j_scalar:
    cmp %r13, %rax
    jge .L_E_j_end
    vmovsd (%rcx, %rax, 8), %xmm2
    vmovsd (%r11, %rax, 8), %xmm3
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r11, %rax, 8)
    inc %rax
    jmp .L_E_j_scalar
.L_E_j_end:
    inc %r9
    jmp .L_E_k
.L_E_k_end:
    inc %r8
    jmp .L_E_i
.L_E_i_end:

    # load dims for F = C*D
    mov -48(%rbp), %r14     # nm
    mov -40(%rbp), %r15     # nl

    # zero F
    zero_mat -80(%rbp), %r13, %r15

    # F = C * D
    mov -88(%rbp), %rbx     # C_base
    xorl %r8d, %r8d         # i = 0
.L_F_i:
    cmp %r13, %r8
    jge .L_F_i_end
    mov %r8, %rax
    imul %r14, %rax         # i * nm
    leaq (%rbx, %rax, 8), %r10   # C_row
    mov -80(%rbp), %rdx
    mov %r8, %rax
    imul %r15, %rax         # i * nl
    leaq (%rdx, %rax, 8), %r11   # F_row
    xorl %r9d, %r9d         # k = 0
.L_F_k:
    cmp %r14, %r9
    jge .L_F_k_end
    movsd (%r10, %r9, 8), %xmm0
    vbroadcastsd %ymm1, %xmm0
    mov -96(%rbp), %rdx     # D_base
    mov %r9, %rax
    imul %r15, %rax         # k * nl
    leaq (%rdx, %rax, 8), %rcx   # D_row
    xorl %eax, %eax         # j = 0
    mov %r15, %rsi
    and $~3, %rsi
.L_F_j_quad:
    cmp %rsi, %rax
    jge .L_F_j_scalar
    vmovupd (%rcx, %rax, 8), %ymm2
    vmovupd (%r11, %rax, 8), %ymm3
    vmulpd %ymm2, %ymm1, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r11, %rax, 8)
    add $4, %rax
    jmp .L_F_j_quad
.L_F_j_scalar:
    cmp %r15, %rax
    jge .L_F_j_end
    vmovsd (%rcx, %rax, 8), %xmm2
    vmovsd (%r11, %rax, 8), %xmm3
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r11, %rax, 8)
    inc %rax
    jmp .L_F_j_scalar
.L_F_j_end:
    inc %r9
    jmp .L_F_k
.L_F_k_end:
    inc %r8
    jmp .L_F_i
.L_F_i_end:

    # zero G
    zero_mat -104(%rbp), %r12, %r15

    # G = E * F
    mov -56(%rbp), %rbx     # E_base
    xorl %r8d, %r8d         # i = 0
.L_G_i:
    cmp %r12, %r8
    jge .L_G_i_end
    mov %r8, %rax
    imul %r13, %rax         # i * nj
    leaq (%rbx, %rax, 8), %r10   # E_row
    mov -104(%rbp), %rdx
    mov %r8, %rax
    imul %r15, %rax         # i * nl
    leaq (%rdx, %rax, 8), %r11   # G_row
    xorl %r9d, %r9d         # k = 0
.L_G_k:
    cmp %r13, %r9
    jge .L_G_k_end
    movsd (%r10, %r9, 8), %xmm0
    vbroadcastsd %ymm1, %xmm0
    mov -80(%rbp), %rdx     # F_base
    mov %r9, %rax
    imul %r15, %rax         # k * nl
    leaq (%rdx, %rax, 8), %rcx   # F_row
    xorl %eax, %eax         # j = 0
    mov %r15, %rsi
    and $~3, %rsi
.L_G_j_quad:
    cmp %rsi, %rax
    jge .L_G_j_scalar
    vmovupd (%rcx, %rax, 8), %ymm2
    vmovupd (%r11, %rax, 8), %ymm3
    vmulpd %ymm2, %ymm1, %ymm2
    vaddpd %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r11, %rax, 8)
    add $4, %rax
    jmp .L_G_j_quad
.L_G_j_scalar:
    cmp %r15, %rax
    jge .L_G_j_end
    vmovsd (%rcx, %rax, 8), %xmm2
    vmovsd (%r11, %rax, 8), %xmm3
    vmulsd %xmm0, %xmm2, %xmm2
    vaddsd %xmm2, %xmm3, %xmm3
    vmovsd %xmm3, (%r11, %rax, 8)
    inc %rax
    jmp .L_G_j_scalar
.L_G_j_end:
    inc %r9
    jmp .L_G_k
.L_G_k_end:
    inc %r8
    jmp .L_G_i
.L_G_i_end:

    addq $112, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
