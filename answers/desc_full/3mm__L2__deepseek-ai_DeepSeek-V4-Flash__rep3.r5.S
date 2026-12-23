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
    
    # Stack parameters (after return address and saved rbp):
    # 16(%rbp) = A, 24(%rbp) = B, 32(%rbp) = F, 40(%rbp) = C, 48(%rbp) = D, 56(%rbp) = G
    movq    16(%rbp), %rax         # A
    movq    24(%rbp), %rdi         # B
    movq    32(%rbp), %r9          # F
    movq    40(%rbp), %rsi         # C - save in a register we won't overwrite
    movq    48(%rbp), %rdx         # D
    movq    56(%rbp), %r11         # G
    
    # We need C pointer preserved - move it to a callee-saved register
    movq    %rsi, %r8              # C pointer in r8

    # Step 1: Zero E (ni*nj elements)
    movq    %r12, %rcx
    imulq   %r13, %rcx             # ni*nj
    xorq    %rsi, %rsi
.Lzero_E:
    cmpq    %rcx, %rsi
    jge     .Lzero_E_done
    movq    $0, (%r10,%rsi,8)
    incq    %rsi
    jmp     .Lzero_E
.Lzero_E_done:

    # Step 2: Compute E = A * B (ni x nj)
    xorq    %rbp, %rbp             # i = 0
.Li_loop1:
    cmpq    %r12, %rbp
    jge     .Ldone_loop1
    xorq    %rsi, %rsi             # j = 0
.Lj_loop1:
    cmpq    %r13, %rsi
    jge     .Lnext_i1
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx             # k = 0
.Lk_loop1:
    cmpq    %r14, %rcx
    jge     .Lstore_E

    # A[i][k]
    movq    %rbp, %rdi
    imulq   %r14, %rdi
    addq    %rcx, %rdi
    shlq    $3, %rdi
    vmovsd  (%rax,%rdi), %xmm1

    # B[k][j]
    movq    %rcx, %rdi
    imulq   %r13, %rdi
    addq    %rsi, %rdi
    shlq    $3, %rdi
    vmovsd  (%rax,%rdi,1), %xmm2   # Wrong - need B pointer
    # Fix: B is in rdi but we overwrote it. Use a different scratch register.
    # Let's use rdi for B pointer instead.
    
    # Actually, let's reload B pointer each time
    movq    24(%rbp), %rdi         # Reload B
    movq    %rcx, %rax
    imulq   %r13, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    vmovsd  (%rdi,%rax), %xmm2

    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk_loop1

.Lstore_E:
    movq    %rbp, %rdi
    imulq   %r13, %rdi
    addq    %rsi, %rdi
    shlq    $3, %rdi
    vmovsd  %xmm0, (%r10,%rdi)
    incq    %rsi
    jmp     .Lj_loop1
.Lnext_i1:
    incq    %rbp
    jmp     .Li_loop1
.Ldone_loop1:

    # Step 3: Zero F (nj*nl elements)
    movq    %r13, %rcx
    imulq   %r15, %rcx
    xorq    %rsi, %rsi
.Lzero_F:
    cmpq    %rcx, %rsi
    jge     .Lzero_F_done
    movq    $0, (%r9,%rsi,8)
    incq    %rsi
    jmp     .Lzero_F
.Lzero_F_done:

    # Step 4: Compute F = C * D (nj x nl)
    xorq    %rbp, %rbp             # i = 0
.Li_loop2:
    cmpq    %r13, %rbp
    jge     .Ldone_loop2
    xorq    %rsi, %rsi             # j = 0
.Lj_loop2:
    cmpq    %r15, %rsi
    jge     .Lnext_i2
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx             # k = 0
.Lk_loop2:
    cmpq    %rbx, %rcx
    jge     .Lstore_F

    # C[i][k]  - C is in r8
    movq    %rbp, %rax
    imulq   %rbx, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    vmovsd  (%r8,%rax), %xmm1

    # D[k][j]  - D is in rdx
    movq    %rcx, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    vmovsd  (%rdx,%rax), %xmm2

    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk_loop2

.Lstore_F:
    movq    %rbp, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    vmovsd  %xmm0, (%r9,%rax)
    incq    %rsi
    jmp     .Lj_loop2
.Lnext_i2:
    incq    %rbp
    jmp     .Li_loop2
.Ldone_loop2:

    # Step 5: Compute G = E * F (ni x nl)
    # E: ni x nj, F: nj x nl
    xorq    %rbp, %rbp             # i = 0
.Li_loop3:
    cmpq    %r12, %rbp
    jge     .Ldone_loop3
    xorq    %rsi, %rsi             # j = 0
.Lj_loop3:
    cmpq    %r15, %rsi
    jge     .Lnext_i3
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx             # k = 0
.Lk_loop3:
    cmpq    %r13, %rcx
    jge     .Lstore_G

    # E[i][k]
    movq    %rbp, %rax
    imulq   %r13, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    vmovsd  (%r10,%rax), %xmm1

    # F[k][j]
    movq    %rcx, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    vmovsd  (%r9,%rax), %xmm2

    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk_loop3

.Lstore_G:
    movq    %rbp, %rax
    imulq   %r15, %rax
    addq    %rsi, %rax
    shlq    $3, %rax
    vmovsd  %xmm0, (%r11,%rax)
    incq    %rsi
    jmp     .Lj_loop3
.Lnext_i3:
    incq    %rbp
    jmp     .Li_loop3
.Ldone_loop3:

    # Clean up
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm3, .-mm3
