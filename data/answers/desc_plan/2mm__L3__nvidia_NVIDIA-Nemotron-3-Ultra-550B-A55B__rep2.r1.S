.section .text
.globl mm2
.type mm2, @function
mm2:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers, align stack
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                # 16-byte alignment

    # ------------------------------------------------------------
    # Save incoming integer arguments to callee-saved registers
    # ------------------------------------------------------------
    movq    %rdi, %rbx              # ni
    movq    %rsi, %rbp              # nj
    movq    %rdx, %r12              # nk
    movq    %rcx, %r13              # nl
    movq    %r8,  %r14              # tmp
    movq    %r9,  %r15              # A

    # ------------------------------------------------------------
    # Load stack arguments (B, C, D) into volatile registers
    # After pushes+sub8: rsp = RSP0-56.
    # 7th arg (B) at RSP0+8 = rsp+64
    # 8th arg (C) at RSP0+16 = rsp+72
    # 9th arg (D) at RSP0+24 = rsp+80
    # ------------------------------------------------------------
    movq    64(%rsp), %rsi          # B
    movq    72(%rsp), %rdi          # C
    movq    80(%rsp), %rdx          # D

    # ------------------------------------------------------------
    # Allocate local stack slots
    # [rsp]      = D_base
    # [rsp+8]    = nj_vec (step1) / nl_vec (step2)
    # [rsp+16]   = nl_vec
    # [rsp+24]   = unused (spare)
    # ------------------------------------------------------------
    subq    $32, %rsp
    movq    %rdx, (%rsp)            # save D_base

    # ------------------------------------------------------------
    # Precompute constants
    # ------------------------------------------------------------
    leaq    (%rbp,%rbp,8), %r8      # r8 = nj*8  (nj8)
    movq    %rbp, %rax
    andq    $-4, %rax
    movq    %rax, 8(%rsp)           # nj_vec
    leaq    (%r13,%r13,8), %rax     # rax = nl*8
    movq    %r13, %r9
    andq    $-4, %r9
    movq    %r9, 16(%rsp)           # nl_vec

    # Broadcast alpha, beta, zero
    vbroadcastsd %xmm0, %ymm2       # ymm2 = alpha
    vbroadcastsd %xmm1, %ymm4       # ymm4 = beta
    vxorpd      %ymm0, %ymm0, %ymm0 # ymm0 = 0

    # ------------------------------------------------------------
    # Step 1: tmp = alpha * A * B   (tmp is ni x nj)
    # ------------------------------------------------------------
    xorq    %r10, %r10              # i = 0
.L_i_loop1:
    # Compute A_row_base = A + i * nk * 8
    movq    %r10, %rax
    imulq   %r12, %rax              # i * nk
    salq    $3, %rax                # *8
    addq    %r15, %rax              # A base
    movq    %rax, %rcx              # rcx = A_row_base

    # Compute tmp_row_base = tmp + i * nj * 8
    movq    %r10, %rax
    imulq   %rbp, %rax              # i * nj
    salq    $3, %rax                # *8
    addq    %r14, %rax              # tmp base
    movq    %rax, %r9               # r9 = tmp_row_base

    # Zero tmp[i, 0:nj]
    xorq    %rax, %rax              # j = 0
.L_zero_vec:
    vmovapd %ymm0, (%r9,%rax,8)
    addq    $4, %rax
    cmpq    8(%rsp), %rax           # nj_vec
    jl      .L_zero_vec
.L_zero_sca:
    cmpq    %rbp, %rax              # nj
    jge     .L_k_loop_init
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r9,%rax,8)
    incq    %rax
    jmp     .L_zero_sca

.L_k_loop_init:
    xorq    %r11, %r11              # k = 0
.L_k_loop:
    # Load A[i,k] and broadcast * alpha
    vmovsd  (%rcx,%r11,8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3     # ymm3 = alpha * A[i,k]

    # B_row = B + k * nj8
    movq    %r11, %rdx
    imulq   %r8, %rdx               # k * nj8
    addq    %rsi, %rdx              # B_row

    # Inner loop over j (vector)
    xorq    %rax, %rax              # j = 0
.L_j_vec_loop1:
    vmovapd (%r9,%rax,8), %ymm1           # tmp_vec
    vfmadd231pd (%rdx,%rax,8), %ymm3, %ymm1 # tmp_vec += ymm3 * B_vec
    vmovapd %ymm1, (%r9,%rax,8)
    addq    $4, %rax
    cmpq    8(%rsp), %rax           # nj_vec
    jl      .L_j_vec_loop1

    # Scalar remainder
.L_j_sca_loop1:
    cmpq    %rbp, %rax              # nj
    jge     .L_k_inc
    vmovsd  (%r9,%rax,8), %xmm1
    vfmadd231sd (%rdx,%rax,8), %xmm3, %xmm1
    vmovsd  %xmm1, (%r9,%rax,8)
    incq    %rax
    jmp     .L_j_sca_loop1

.L_k_inc:
    incq    %r11
    cmpq    %r12, %r11              # nk
    jl      .L_k_loop

    incq    %r10
    cmpq    %rbx, %r10              # ni
    jl      .L_i_loop1

    # ------------------------------------------------------------
    # Step 2: D = beta * D + tmp * C   (D is ni x nl)
    # ------------------------------------------------------------
    movq    (%rsp), %rsi            # reload D_base
    leaq    (%r13,%r13,8), %r8      # r8 = nl8
    movq    %rbp, %r11
    salq    $3, %r11                # r11 = nj8 (tmp row stride)

    xorq    %r10, %r10              # i = 0
.L_i_loop2:
    # rax = D_row = D + i * nl8
    movq    %r10, %rax
    imulq   %r8, %rax
    addq    %rsi, %rax

    # r9 = tmp_row = tmp + i * nj8
    movq    %r10, %rcx
    imulq   %r11, %rcx
    addq    %r14, %rcx
    movq    %rcx, %r9

    # Scale D_row by beta
    xorq    %r12, %r12              # l = 0
.L_scale_vec:
    vmovapd (%rax,%r12,8), %ymm1
    vmulpd  %ymm4, %ymm1, %ymm1
    vmovapd %ymm1, (%rax,%r12,8)
    addq    $4, %r12
    cmpq    16(%rsp), %r12          # nl_vec
    jl      .L_scale_vec
.L_scale_sca:
    cmpq    %r13, %r12              # nl
    jge     .L_j_loop_init
    vmovsd  (%rax,%r12,8), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax,%r12,8)
    incq    %r12
    jmp     .L_scale_sca

.L_j_loop_init:
    xorq    %r11, %r11              # j = 0
.L_j_loop:
    # Broadcast tmp[i,j]
    vmovsd  (%r9,%r11,8), %xmm5
    vbroadcastsd %xmm5, %ymm5

    # C_row = C + j * nl8
    movq    %r11, %rdx
    imulq   %r8, %rdx
    addq    %rdi, %rdx

    # Inner loop over l (vector)
    xorq    %r12, %r12              # l = 0
.L_l_vec_loop:
    vmovapd (%rax,%r12,8), %ymm1
    vfmadd231pd (%rdx,%r12,8), %ymm5, %ymm1
    vmovapd %ymm1, (%rax,%r12,8)
    addq    $4, %r12
    cmpq    16(%rsp), %r12          # nl_vec
    jl      .L_l_vec_loop

    # Scalar remainder
.L_l_sca_loop:
    cmpq    %r13, %r12              # nl
    jge     .L_j_inc
    vmovsd  (%rax,%r12,8), %xmm1
    vfmadd231sd (%rdx,%r12,8), %xmm5, %xmm1
    vmovsd  %xmm1, (%rax,%r12,8)
    incq    %r12
    jmp     .L_l_sca_loop

.L_j_inc:
    incq    %r11
    cmpq    %rbp, %r11              # nj
    jl      .L_j_loop

    incq    %r10
    cmpq    %rbx, %r10              # ni
    jl      .L_i_loop2

    # ------------------------------------------------------------
    # Epilogue
    # ------------------------------------------------------------
    vzeroupper
    addq    $32, %rsp
    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
.size mm2, .-mm2
