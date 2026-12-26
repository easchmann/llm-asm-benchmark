.section .text
.globl mm2
.type mm2, @function
mm2:
    # ------------------------------------------------------------
    # Prologue: save callee-saved, align stack to 16 bytes
    # ------------------------------------------------------------
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp                # now rsp%16=0 (since entry rsp%16=8, 6 pushes=48, 8+48=56%16=8, sub 8 -> 64%16=0)
    # Stack layout after this:
    # [rsp] to [rsp+7] : padding for alignment (8 bytes)
    # We'll use [rsp+8] ... for locals.
    # But we also need to access stack arguments. After pushes+sub8, rsp = entry_rsp - 56.
    # 7th arg (B) at entry_rsp+8 = rsp+64
    # 8th arg (C) at entry_rsp+16 = rsp+72
    # 9th arg (D) at entry_rsp+24 = rsp+80

    # ------------------------------------------------------------
    # Save arguments to registers / stack locals
    # ------------------------------------------------------------
    movq    %rdi, %rbx              # ni
    movq    %rsi, %rbp              # nj
    movq    %rdx, %r12              # nk
    movq    %rcx, %r13              # nl
    movq    %r8,  %r14              # tmp
    movq    %r9,  %r15              # A

    movq    64(%rsp), %r8           # B base -> save in r8 (volatile, but we'll keep it)
    movq    72(%rsp), %r9           # C base -> save in r9
    movq    80(%rsp), %r10          # D base -> save in r10

    # Allocate locals on stack (32 bytes) after the alignment padding
    subq    $32, %rsp
    # Now rsp points to locals area.
    # We'll store:
    # [rsp]      = nj8
    # [rsp+8]    = nj_vec
    # [rsp+16]   = nl8
    # [rsp+24]   = nl_vec

    # ------------------------------------------------------------
    # Precompute constants
    # ------------------------------------------------------------
    leaq    (%rbp,%rbp,8), %rax     # nj*8
    movq    %rax, (%rsp)            # nj8
    movq    %rbp, %rax
    andq    $-4, %rax
    movq    %rax, 8(%rsp)           # nj_vec

    leaq    (%r13,%r13,8), %rax     # nl*8
    movq    %rax, 16(%rsp)          # nl8
    movq    %r13, %rax
    andq    $-4, %rax
    movq    %rax, 24(%rsp)          # nl_vec

    # Broadcast alpha, beta, zero
    vbroadcastsd %xmm0, %ymm2       # ymm2 = alpha
    vbroadcastsd %xmm1, %ymm3       # ymm3 = beta
    vxorpd      %ymm0, %ymm0, %ymm0 # ymm0 = 0

    # ------------------------------------------------------------
    # Step 1: tmp = alpha * A * B
    # ------------------------------------------------------------
    xorq    %r11, %r11              # i = 0
.L_i_loop1:
    # A_row = A + i * nk * 8
    movq    %r11, %rax
    imulq   %r12, %rax              # i * nk
    salq    $3, %rax
    addq    %r15, %rax              # rax = A_row

    # tmp_row = tmp + i * nj * 8
    movq    %r11, %rcx
    imulq   %rbp, %rcx              # i * nj
    salq    $3, %rcx
    addq    %r14, %rcx              # rcx = tmp_row

    # Zero tmp_row[0:nj]
    xorq    %rdx, %rdx              # j = 0
.L_zero_vec1:
    cmpq    8(%rsp), %rdx           # nj_vec
    jge     .L_zero_sca1
    vmovupd %ymm0, (%rcx,%rdx,8)
    addq    $4, %rdx
    jmp     .L_zero_vec1
.L_zero_sca1:
    cmpq    %rbp, %rdx              # nj
    jge     .L_k_loop_init1
    vxorpd  %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%rdx,8)
    incq    %rdx
    jmp     .L_zero_sca1

.L_k_loop_init1:
    xorq    %rdx, %rdx              # k = 0
.L_k_loop1:
    # Load A[i,k] and broadcast * alpha
    vmovsd  (%rax,%rdx,8), %xmm1
    vbroadcastsd %xmm1, %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1     # ymm1 = alpha * A[i,k]

    # B_row = B + k * nj8
    movq    %rdx, %rsi
    imulq   (%rsp), %rsi            # k * nj8
    addq    %r8, %rsi               # rsi = B_row (r8 holds B base)

    # Inner loop over j (vector)
    xorq    %rdi, %rdi              # j = 0
.L_j_vec_loop1:
    cmpq    8(%rsp), %rdi           # nj_vec
    jge     .L_j_sca_loop1
    vmovupd (%rcx,%rdi,8), %ymm4
    vfmadd231pd (%rsi,%rdi,8), %ymm1, %ymm4
    vmovupd %ymm4, (%rcx,%rdi,8)
    addq    $4, %rdi
    jmp     .L_j_vec_loop1

.L_j_sca_loop1:
    cmpq    %rbp, %rdi              # nj
    jge     .L_k_inc1
    vmovsd  (%rcx,%rdi,8), %xmm4
    vfmadd231sd (%rsi,%rdi,8), %xmm1, %xmm4
    vmovsd  %xmm4, (%rcx,%rdi,8)
    incq    %rdi
    jmp     .L_j_sca_loop1

.L_k_inc1:
    incq    %rdx
    cmpq    %r12, %rdx              # nk
    jl      .L_k_loop1

    incq    %r11
    cmpq    %rbx, %r11              # ni
    jl      .L_i_loop1

    # ------------------------------------------------------------
    # Step 2: D = beta * D + tmp * C
    # ------------------------------------------------------------
    xorq    %r11, %r11              # i = 0
.L_i_loop2:
    # D_row = D + i * nl8
    movq    %r11, %rax
    imulq   16(%rsp), %rax          # i * nl8
    addq    %r10, %rax              # rax = D_row (r10 holds D base)

    # tmp_row = tmp + i * nj8
    movq    %r11, %rcx
    imulq   (%rsp), %rcx            # i * nj8
    addq    %r14, %rcx              # rcx = tmp_row

    # Scale D_row by beta
    xorq    %rdx, %rdx              # l = 0
.L_scale_vec:
    cmpq    24(%rsp), %rdx          # nl_vec
    jge     .L_scale_sca
    vmovupd (%rax,%rdx,8), %ymm1
    vmulpd  %ymm3, %ymm1, %ymm1
    vmovupd %ymm1, (%rax,%rdx,8)
    addq    $4, %rdx
    jmp     .L_scale_vec
.L_scale_sca:
    cmpq    %r13, %rdx              # nl
    jge     .L_j_loop_init2
    vmovsd  (%rax,%rdx,8), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax,%rdx,8)
    incq    %rdx
    jmp     .L_scale_sca

.L_j_loop_init2:
    xorq    %rdi, %rdi              # j = 0
.L_j_loop2:
    # Broadcast tmp[i,j]
    vmovsd  (%rcx,%rdi,8), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # C_row = C + j * nl8
    movq    %rdi, %rsi
    imulq   16(%rsp), %rsi          # j * nl8
    addq    %r9, %rsi               # rsi = C_row (r9 holds C base)

    # Inner loop over l (vector)
    xorq    %rdx, %rdx              # l = 0
.L_l_vec_loop:
    cmpq    24(%rsp), %rdx          # nl_vec
    jge     .L_l_sca_loop
    vmovupd (%rax,%rdx,8), %ymm1
    vfmadd231pd (%rsi,%rdx,8), %ymm4, %ymm1
    vmovupd %ymm1, (%rax,%rdx,8)
    addq    $4, %rdx
    jmp     .L_l_vec_loop

.L_l_sca_loop:
    cmpq    %r13, %rdx              # nl
    jge     .L_j_inc2
    vmovsd  (%rax,%rdx,8), %xmm1
    vfmadd231sd (%rsi,%rdx,8), %xmm4, %xmm1
    vmovsd  %xmm1, (%rax,%rdx,8)
    incq    %rdx
    jmp     .L_l_sca_loop

.L_j_inc2:
    incq    %rdi
    cmpq    %rbp, %rdi              # nj
    jl      .L_j_loop2

    incq    %r11
    cmpq    %rbx, %r11              # ni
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
