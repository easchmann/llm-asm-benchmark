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
    movq    56(%rbp), %r11         # G

    # Step 1: Zero E (ni*nj elements)
    movq    %r12, %rcx
    imulq   %r13, %rcx             # ni*nj
    xorq    %r8, %r8
.Lzero_E:
    cmpq    %rcx, %r8
    jge     .Lzero_E_done
    movq    $0, (%r10,%r8,8)
    incq    %r8
    jmp     .Lzero_E
.Lzero_E_done:

    # Step 2: Compute E = A * B (ni x nj)
    xorq    %r8, %r8               # i = 0
.Li_loop1:
    cmpq    %r12, %r8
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
    movq    %r8, %rsi
    imulq   %r14, %rsi
    addq    %rcx, %rsi
    shlq    $3, %rsi
    vmovsd  (%rax,%rsi), %xmm1

    # B[k][j]
    movq    %rcx, %rsi
    imulq   %r13, %rsi
    addq    %rbp, %rsi
    shlq    $3, %rsi
    vmovsd  (%rdi,%rsi), %xmm2

    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk_loop1

.Lstore_E:
    movq    %r8, %rsi
    imulq   %r13, %rsi
    addq    %rbp, %rsi
    shlq    $3, %rsi
    vmovsd  %xmm0, (%r10,%rsi)
    incq    %rbp
    jmp     .Lj_loop1
.Lnext_i1:
    incq    %r8
    jmp     .Li_loop1
.Ldone_loop1:

    # Step 3: Zero F (nj*nl elements)
    movq    %r13, %rcx
    imulq   %r15, %rcx
    xorq    %r8, %r8
.Lzero_F:
    cmpq    %rcx, %r8
    jge     .Lzero_F_done
    movq    $0, (%r9,%r8,8)
    incq    %r8
    jmp     .Lzero_F
.Lzero_F_done:

    # Step 4: Compute F = C * D (nj x nl)
    xorq    %r8, %r8               # i = 0
.Li_loop2:
    cmpq    %r13, %r8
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
    movq    %r8, %rsi
    imulq   %rbx, %rsi
    addq    %rcx, %rsi
    shlq    $3, %rsi
    vmovsd  (%rsi,%rsi,1), %xmm1   # Use actual C pointer stored in rsi register? No, fix below

    # Actually load C[i][k] correctly
    movq    %r8, %rsi
    imulq   %rbx, %rsi
    addq    %rcx, %rsi
    shlq    $3, %rsi
    addq    %rsi, %rsi             # Double the offset to get correct instruction
    # Wait, need to use C pointer. Let me recompute:
    # C is stored in rsi register? No, rsi was overwritten. Let me use a different register.
    
    # Actually, C pointer is in the original rsi, but we've overwritten it.
    # We need to save C pointer separately. Let me use rbx for nm, but also need to save C.
    # Let me just compute correct address directly using C pointer.
    # C is at 40(%rbp), which was loaded into %rsi earlier, but %rsi is now used as a scratch.
    # Let me re-load C pointer each time.
    
    movq    40(%rbp), %rsi         # Reload C pointer
    movq    %r8, %rax
    imulq   %rbx, %rax
    addq    %rcx, %rax
    shlq    $3, %rax
    vmovsd  (%rsi,%rax), %xmm1

    # D[k][j]
    movq    %rcx, %rsi
    imulq   %r15, %rsi
    addq    %rbp, %rsi
    shlq    $3, %rsi
    vmovsd  (%rdx,%rsi), %xmm2

    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk_loop2

.Lstore_F:
    movq    %r8, %rsi
    imulq   %r15, %rsi
    addq    %rbp, %rsi
    shlq    $3, %rsi
    vmovsd  %xmm0, (%r9,%rsi)
    incq    %rbp
    jmp     .Lj_loop2
.Lnext_i2:
    incq    %r8
    jmp     .Li_loop2
.Ldone_loop2:

    # Step 5: Compute G = E * F (ni x nl)
    # E: ni x nj, F: nj x nl
    xorq    %r8, %r8               # i = 0
.Li_loop3:
    cmpq    %r12, %r8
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
    movq    %r8, %rsi
    imulq   %r13, %rsi
    addq    %rcx, %rsi
    shlq    $3, %rsi
    vmovsd  (%r10,%rsi), %xmm1

    # F[k][j]
    movq    %rcx, %rsi
    imulq   %r15, %rsi
    addq    %rbp, %rsi
    shlq    $3, %rsi
    vmovsd  (%r9,%rsi), %xmm2

    vfmadd231sd %xmm2, %xmm1, %xmm0
    incq    %rcx
    jmp     .Lk_loop3

.Lstore_G:
    movq    %r8, %rsi
    imulq   %r15, %rsi
    addq    %rbp, %rsi
    shlq    $3, %rsi
    vmovsd  %xmm0, (%r11,%rsi)
    incq    %rbp
    jmp     .Lj_loop3
.Lnext_i3:
    incq    %r8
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
