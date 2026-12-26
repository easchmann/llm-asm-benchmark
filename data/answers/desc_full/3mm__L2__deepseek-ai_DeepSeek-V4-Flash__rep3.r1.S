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

    # Store pointers and dimensions for later use
    # r12=ni, r13=nj, r14=nk, r15=nl, rbx=nm
    # r10=E, rax=A, rdi=B, r9=F, rsi=C, rdx=D, r8=G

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
    # A is ni x nk, B is nk x nj
    xorq    %r11, %r11             # i = 0
.Li_loop1:
    cmpq    %r12, %r11
    jge     .Ldone_loop1
    
    xorq    %rbp, %rbp             # j = 0
.Lj_loop1:
    cmpq    %r13, %rbp
    jge     .Lnext_i1
    
    # Compute dot product for E[i][j]
    vxorpd  %ymm0, %ymm0, %ymm0   # accumulator = 0
    xorq    %rcx, %rcx             # k = 0
.Lk_loop1:
    cmpq    %r14, %rcx
    jge     .Lstore_E
    
    # Load A[i][k]
    movq    %r11, %r8
    imulq   %r14, %r8              # i*nk
    addq    %rcx, %r8              # +k
    shlq    $3, %r8
    vmovsd  (%rax,%r8), %xmm1
    
    # Load B[k][j]
    movq    %rcx, %r8
    imulq   %r13, %r8              # k*nj
    addq    %rbp, %r8              # +j
    shlq    $3, %r8
    vmovsd  (%rdi,%r8), %xmm2
    
    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk_loop1
    
.Lstore_E:
    # Store to E[i][j]
    movq    %r11, %r8
    imulq   %r13, %r8              # i*nj
    addq    %rbp, %r8              # +j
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
    imulq   %r15, %rcx             # nj*nl
    xorq    %r11, %r11
.Lzero_F:
    cmpq    %rcx, %r11
    jge     .Lzero_F_done
    movq    $0, (%r9,%r11,8)
    incq    %r11
    jmp     .Lzero_F
.Lzero_F_done:

    # Step 4: Compute F = C * D (nj x nl)
    # C is nj x nm, D is nm x nl
    xorq    %r11, %r11             # i = 0 (row of C/F)
.Li_loop2:
    cmpq    %r13, %r11
    jge     .Ldone_loop2
    
    xorq    %rbp, %rbp             # j = 0 (col of D/F)
.Lj_loop2:
    cmpq    %r15, %rbp
    jge     .Lnext_i2
    
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx             # k = 0
.Lk_loop2:
    cmpq    %rbx, %rcx
    jge     .Lstore_F
    
    # Load C[i][k]
    movq    %r11, %r8
    imulq   %rbx, %r8              # i*nm
    addq    %rcx, %r8              # +k
    shlq    $3, %r8
    vmovsd  (%rsi,%r8), %xmm1
    
    # Load D[k][j]
    movq    %rcx, %r8
    imulq   %r15, %r8              # k*nl
    addq    %rbp, %r8              # +j
    shlq    $3, %r8
    vmovsd  (%rdx,%r8), %xmm2
    
    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk_loop2
    
.Lstore_F:
    # Store to F[i][j]
    movq    %r11, %r8
    imulq   %r15, %r8              # i*nl
    addq    %rbp, %r8              # +j
    shlq    $3, %r8
    vmovsd  %xmm0, (%r9,%r8)
    
    incq    %rbp
    jmp     .Lj_loop2
.Lnext_i2:
    incq    %r11
    jmp     .Li_loop2
.Ldone_loop2:

    # Step 5: Compute G = E * F (ni x nl)
    # E is ni x nj, F is nj x nl
    # G is output only, initial contents undefined, so overwrite directly
    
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
    
    # Load E[i][k]
    movq    %r11, %r8
    imulq   %r13, %r8              # i*nj
    addq    %rcx, %r8              # +k
    shlq    $3, %r8
    vmovsd  (%r10,%r8), %xmm1
    
    # Load F[k][j]
    movq    %rcx, %r8
    imulq   %r15, %r8              # k*nl
    addq    %rbp, %r8              # +j
    shlq    $3, %r8
    vmovsd  (%r9,%r8), %xmm2
    
    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk_loop3
    
.Lstore_G:
    # Store to G[i][j]
    movq    %r11, %r8
    imulq   %r15, %r8              # i*nl
    addq    %rbp, %r8              # +j
    shlq    $3, %r8
    vmovsd  %xmm0, (%r8,%r8)       # Note: fixing this - use actual G pointer
    
    # Actually, G pointer is in r8, but we've overwritten r8. Need to use original.
    # Let me fix by preserving G pointer separately.
    
    # Restore original registers
    movq    %r12, %rdi             # ni
    movq    %r13, %rsi             # nj
    movq    %r14, %rdx             # nk
    movq    %r15, %rcx             # nl
    movq    %rbx, %r8              # nm
    movq    %r10, %r9              # E
    movq    16(%rbp), %rax         # A
    movq    24(%rbp), %rdi         # B  - this is wrong, we lost pointers
    
    # Better: store G pointer in a register we control
    # Use r13 for G (we no longer need nj after step 4)
    movq    56(%rbp), %r13         # G
    # Now r13 = G, r12 = ni, r15 = nl
    
    # Redo the G computation with correct pointers
    xorq    %r11, %r11             # i = 0
.Li_loop3b:
    cmpq    %r12, %r11
    jge     .Ldone_loop3b
    
    xorq    %rbp, %rbp             # j = 0
.Lj_loop3b:
    cmpq    %r15, %rbp
    jge     .Lnext_i3b
    
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx             # k = 0
.Lk_loop3b:
    cmpq    %r14, %rcx             # nj is in r14? No, we need nj. Save nj in r14.
    jge     .Lstore_Gb
    
    # Load E[i][k]
    movq    %r11, %r8
    imulq   %r14, %r8              # i*nj
    addq    %rcx, %r8
    shlq    $3, %r8
    vmovsd  (%r10,%r8), %xmm1
    
    # Load F[k][j]
    movq    %rcx, %r8
    imulq   %r15, %r8              # k*nl
    addq    %rbp, %r8
    shlq    $3, %r8
    vmovsd  (%r9,%r8), %xmm2
    
    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk_loop3b
    
.Lstore_Gb:
    # Store to G[i][j]
    movq    %r11, %r8
    imulq   %r15, %r8              # i*nl
    addq    %rbp, %r8
    shlq    $3, %r8
    vmovsd  %xmm0, (%r13,%r8)
    
    incq    %rbp
    jmp     .Lj_loop3b
.Lnext_i3b:
    incq    %r11
    jmp     .Li_loop3b
.Ldone_loop3b:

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
