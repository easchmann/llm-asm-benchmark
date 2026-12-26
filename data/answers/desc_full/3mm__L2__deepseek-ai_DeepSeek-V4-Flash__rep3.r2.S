    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save parameters
    movq    %rdi, %r12             # ni
    movq    %rsi, %r13             # nj
    movq    %rdx, %r14             # nk
    movq    %rcx, %r15             # nl
    movq    %r8, %rbx              # nm
    movq    %r9, %r10              # E
    movq    16(%rbp), %rax         # A
    movq    24(%rbp), %rdi         # B
    movq    32(%rbp), %r9          # F
    movq    40(%rbp), %rsi         # C
    movq    48(%rbp), %rdx         # D
    movq    56(%rbp), %r8          # G

    # Step 1: Zero E (ni*nj elements)
    movq    %r12, %rcx
    imulq   %r13, %rcx             # ni*nj
    xorq    %r11, %r11
.Lzero_E:
    cmpq    %rcx, %r11
    jge     .Lzero_E_done
    movq    $0, (%r10,%r11,8)
    incq    %r11
    jmp     .Lzero_E
.Lzero_E_done:

    # Step 2: Compute E = A * B (ni x nj)
    # A: ni x nk, B: nk x nj
    xorq    %r11, %r11             # i = 0
.Li_loop1:
    cmpq    %r12, %r11
    jge     .Ldone_loop1
    xorq    %rbp, %rbp             # j = 0
.Lj_loop1:
    cmpq    %r13, %rbp
    jge     .Lnext_i1
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx             # k = 0
.Lk_loop1:
    cmpq    %r14, %rcx
    jge     .Lstore_E

    # A[i][k]
    movq    %r11, %r8
    imulq   %r14, %r8
    addq    %rcx, %r8
    shlq    $3, %r8
    vmovsd  (%rax,%r8), %xmm1

    # B[k][j]
    movq    %rcx, %r8
    imulq   %r13, %r8
    addq    %rbp, %r8
    shlq    $3, %r8
    vmovsd  (%rdi,%r8), %xmm2

    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk_loop1

.Lstore_E:
    movq    %r11, %r8
    imulq   %r13, %r8
    addq    %rbp, %r8
    shlq    $3, %r8
    vmovsd  %xmm0, (%r10,%r8)
    incq    %rbp
    jmp     .Lj_loop1
.Lnext_i1:
    incq    %r11
    jmp     .Li_loop1
.Ldone_loop1:

    # Step 3: Zero F (nj*nl elements)
    movq    %r13, %rcx
    imulq   %r15, %rcx
    xorq    %r11, %r11
.Lzero_F:
    cmpq    %rcx, %r11
    jge     .Lzero_F_done
    movq    $0, (%r9,%r11,8)
    incq    %r11
    jmp     .Lzero_F
.Lzero_F_done:

    # Step 4: Compute F = C * D (nj x nl)
    # C: nj x nm, D: nm x nl
    xorq    %r11, %r11             # i = 0
.Li_loop2:
    cmpq    %r13, %r11
    jge     .Ldone_loop2
    xorq    %rbp, %rbp             # j = 0
.Lj_loop2:
    cmpq    %r15, %rbp
    jge     .Lnext_i2
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx             # k = 0
.Lk_loop2:
    cmpq    %rbx, %rcx
    jge     .Lstore_F

    # C[i][k]
    movq    %r11, %r8
    imulq   %rbx, %r8
    addq    %rcx, %r8
    shlq    $3, %r8
    vmovsd  (%rsi,%r8), %xmm1

    # D[k][j]
    movq    %rcx, %r8
    imulq   %r15, %r8
    addq    %rbp, %r8
    shlq    $3, %r8
    vmovsd  (%rdx,%r8), %xmm2

    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk_loop2

.Lstore_F:
    movq    %r11, %r8
    imulq   %r15, %r8
    addq    %rbp, %r8
    shlq    $3, %r8
    vmovsd  %xmm0, (%r9,%r8)
    incq    %rbp
    jmp     .Lj_loop2
.Lnext_i2:
    incq    %r11
    jmp     .Li_loop2
.Ldone_loop2:

    # Step 5: Compute G = E * F (ni x nl)
    # E: ni x nj, F: nj x nl
    # Save original G pointer (we will overwrite r8 in loop)
    movq    %r8, %rbx              # save G into rbx (we still have nm saved in rbx, but nm not needed now)

    xorq    %r11, %r11             # i = 0
.Li_loop3:
    cmpq    %r12, %r11
    jge     .Ldone_loop3
    xorq    %rbp, %rbp             # j = 0
.Lj_loop3:
    cmpq    %r15, %rbp
    jge     .Lnext_i3
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx             # k = 0
.Lk_loop3:
    cmpq    %r13, %rcx
    jge     .Lstore_G

    # E[i][k]
    movq    %r11, %r8
    imulq   %r13, %r8
    addq    %rcx, %r8
    shlq    $3, %r8
    vmovsd  (%r10,%r8), %xmm1

    # F[k][j]
    movq    %rcx, %r8
    imulq   %r15, %r8
    addq    %rbp, %r8
    shlq    $3, %r8
    vmovsd  (%r9,%r8), %xmm2

    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk_loop3

.Lstore_G:
    movq    %r11, %r8
    imulq   %r15, %r8
    addq    %rbp, %r8
    shlq    $3, %r8
    vmovsd  %xmm0, (%rbx,%r8)      # use saved G pointer in rbx
    incq    %rbp
    jmp     .Lj_loop3
.Lnext_i3:
    incq    %r11
    jmp     .Li_loop3
.Ldone_loop3:

    # Clean up
    movq    -8(%rbp), %rbx
    movq    -16(%rbp), %r12
    movq    -24(%rbp), %r13
    movq    -32(%rbp), %r14
    movq    -40(%rbp), %r15
    addq    $8, %rsp
    popq    %rbp
    ret
    .size mm3, .-mm3
