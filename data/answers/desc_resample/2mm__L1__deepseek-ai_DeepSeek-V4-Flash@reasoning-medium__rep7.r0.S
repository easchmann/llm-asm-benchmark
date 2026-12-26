.text
.globl mm2

mm2:
    # Save callee-saved registers
    push %rbp
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15
    # Allocate 24 bytes to store C and D pointers later
    sub $24, %rsp

    # Save parameters
    mov %rdi, %r12        # ni
    mov %rsi, %r13        # nj
    mov %rdx, %r14        # nk
    mov %rcx, %r15        # nl
    mov %r8, %rbx         # tmp
    mov %r9, %rbp         # A

    # Load stack arguments B, C, D
    mov 80(%rsp), %r10    # B (original stack + 8, after pushes and sub)
    mov 88(%rsp), %r11    # C
    mov 96(%rsp), %r8     # D
    # Store C and D for later use
    mov %r11, 0(%rsp)
    mov %r8, 8(%rsp)

    # Save alpha and beta in xmm14 / xmm15
    vmovapd %xmm0, %xmm14
    vmovapd %xmm1, %xmm15

    # ---------------------------------------------------------------
    # Compute tmp = alpha * A * B
    #   for i in [0, ni)
    #     tmp_row = tmp + i*nj   (already zeroed)
    #     for k in [0, nk)
    #       a = alpha * A[i][k]
    #       tmp_row[j] += a * B[k][j]
    # ---------------------------------------------------------------
    xor %r9, %r9          # i = 0
.L_AB_i_loop:
    cmp %r12, %r9
    jge .L_AB_done

    # tmp_row = tmp + i*nj
    mov %r9, %rax
    imul %r13, %rax
    shl $3, %rax
    lea (%rbx,%rax), %rdi   # rdi = tmp_row

    # Zero tmp_row (scalar + vector)
    xor %rcx, %rcx          # j = 0
    vxorpd %ymm0, %ymm0, %ymm0
.L_AB_clear_loop:
    mov %r13, %rdx
    sub %rcx, %rdx          # remaining = nj - j
    cmp $4, %rdx
    jl .L_AB_clear_scalar
    vmovupd %ymm0, (%rdi,%rcx,8)
    add $4, %rcx
    jmp .L_AB_clear_loop
.L_AB_clear_scalar:
    test %rdx, %rdx
    jz .L_AB_clear_done
.L_AB_clear_scalar_loop:
    movq $0, (%rdi,%rcx,8)
    incq %rcx
    decq %rdx
    jnz .L_AB_clear_scalar_loop
.L_AB_clear_done:

    # k loop
    xor %r11, %r11          # k = 0
.L_AB_k_loop:
    cmp %r14, %r11
    jge .L_AB_next_i

    # a = alpha * A[i][k]
    mov %r9, %rax
    imul %r14, %rax
    add %r11, %rax
    vmovsd (%rbp,%rax,8), %xmm0
    vmulsd %xmm14, %xmm0, %xmm0    # xmm0 = alpha * A
    vbroadcastsd %xmm0, %ymm1      # ymm1 = {a,a,a,a}

    # j loop (vector)
    xor %rcx, %rcx          # j = 0
.L_AB_j_loop:
    mov %r13, %rdx
    sub %rcx, %rdx
    cmp $4, %rdx
    jl .L_AB_j_scalar_tail

    # load B[k][j..j+3]
    mov %r11, %rax
    imul %r13, %rax
    add %rcx, %rax
    vmovupd (%r10,%rax,8), %ymm2

    # load tmp_row[j..j+3]
    vmovupd (%rdi,%rcx,8), %ymm3

    # tmp += a * B
    vmulpd %ymm1, %ymm2, %ymm4
    vaddpd %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%rdi,%rcx,8)

    add $4, %rcx
    jmp .L_AB_j_loop

.L_AB_j_scalar_tail:
    test %rdx, %rdx
    jz .L_AB_k_next
.L_AB_j_scalar_loop:
    mov %r11, %rax
    imul %r13, %rax
    add %rcx, %rax
    vmovsd (%r10,%rax,8), %xmm2
    vmovsd (%rdi,%rcx,8), %xmm3
    vmulsd %xmm0, %xmm2, %xmm2    # a * B
    vaddsd %xmm3, %xmm2, %xmm2
    vmovsd %xmm2, (%rdi,%rcx,8)
    incq %rcx
    decq %rdx
    jnz .L_AB_j_scalar_loop
.L_AB_j_scalar_tail_end:

.L_AB_k_next:
    incq %r11
    jmp .L_AB_k_loop

.L_AB_next_i:
    incq %r9
    jmp .L_AB_i_loop

.L_AB_done:

    # ---------------------------------------------------------------
    # Compute D = beta * D + tmp * C
    #   for i in [0, ni)
    #     D_row = D + i*nl
    #     tmp_row = tmp + i*nj
    #     D_row *= beta
    #     for k in [0, nj)
    #       t = tmp_row[k]
    #       D_row[l] += t * C[k][l]
    # ---------------------------------------------------------------
    mov 0(%rsp), %r11      # C base
    mov 8(%rsp), %r10      # D base

    xor %r9, %r9           # i = 0
.L_D_i_loop:
    cmp %r12, %r9
    jge .L_D_done

    # D_row = D + i*nl
    mov %r9, %rax
    imul %r15, %rax
    shl $3, %rax
    lea (%r10,%rax), %rdi   # rdi = D_row

    # tmp_row = tmp + i*nj
    mov %r9, %rax
    imul %r13, %rax
    shl $3, %rax
    lea (%rbx,%rax), %rsi   # rsi = tmp_row

    # Scale D_row by beta
    vbroadcastsd %xmm15, %ymm7
    xor %rcx, %rcx          # l = 0
.L_D_scale_loop:
    mov %r15, %rdx
    sub %rcx, %rdx
    cmp $4, %rdx
    jl .L_D_scale_scalar
    vmovupd (%rdi,%rcx,8), %ymm0
    vmulpd %ymm7, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi,%rcx,8)
    add $4, %rcx
    jmp .L_D_scale_loop
.L_D_scale_scalar:
    test %rdx, %rdx
    jz .L_D_scale_done
.L_D_scale_scalar_loop:
    vmovsd (%rdi,%rcx,8), %xmm0
    vmulsd %xmm15, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi,%rcx,8)
    incq %rcx
    decq %rdx
    jnz .L_D_scale_scalar_loop
.L_D_scale_done:

    # k loop (over tmp columns)
    xor %r8, %r8           # k = 0
.L_D_k_loop:
    cmp %r13, %r8
    jge .L_D_next_i

    # t = tmp_row[k]
    vmovsd (%rsi,%r8,8), %xmm0
    vbroadcastsd %xmm0, %ymm2      # {t,t,t,t}

    # l loop (vector)
    xor %rcx, %rcx         # l = 0
.L_D_j_loop:
    mov %r15, %rdx
    sub %rcx, %rdx
    cmp $4, %rdx
    jl .L_D_j_scalar_tail

    # load C[k][l..l+3]
    mov %r8, %rax
    imul %r15, %rax
    add %rcx, %rax
    vmovupd (%r11,%rax,8), %ymm1

    # load D_row[l..l+3]
    vmovupd (%rdi,%rcx,8), %ymm3

    # D += t * C
    vmulpd %ymm2, %ymm1, %ymm4
    vaddpd %ymm3, %ymm4, %ymm3
    vmovupd %ymm3, (%rdi,%rcx,8)

    add $4, %rcx
    jmp .L_D_j_loop

.L_D_j_scalar_tail:
    test %rdx, %rdx
    jz .L_D_k_next
.L_D_j_scalar_loop:
    mov %r8, %rax
    imul %r15, %rax
    add %rcx, %rax
    vmovsd (%r11,%rax,8), %xmm1
    vmovsd (%rdi,%rcx,8), %xmm3
    vmulsd %xmm0, %xmm1, %xmm1    # t * C
    vaddsd %xmm3, %xmm1, %xmm1
    vmovsd %xmm1, (%rdi,%rcx,8)
    incq %rcx
    decq %rdx
    jnz .L_D_j_scalar_loop
.L_D_j_scalar_tail_end:

.L_D_k_next:
    incq %r8
    jmp .L_D_k_loop

.L_D_next_i:
    incq %r9
    jmp .L_D_i_loop

.L_D_done:

    # Epilogue
    add $24, %rsp
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    pop %rbp
    ret
