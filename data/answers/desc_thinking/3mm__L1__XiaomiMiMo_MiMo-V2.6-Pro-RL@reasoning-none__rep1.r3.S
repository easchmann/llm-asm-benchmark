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
    subq    $120, %rsp

    # Save arguments (rbp-40..rbp-8 are saved callee-saved regs)
    movq    %rdi, -48(%rbp)       # ni
    movq    %rsi, -56(%rbp)       # nj
    movq    %rdx, -64(%rbp)       # nk
    movq    %rcx, -72(%rbp)       # nl
    movq    %r8,  -80(%rbp)       # nm
    movq    %r9,  -88(%rbp)       # E

    movq    16(%rbp), %rax
    movq    %rax, -96(%rbp)       # A
    movq    24(%rbp), %rax
    movq    %rax, -104(%rbp)      # B
    movq    32(%rbp), %rax
    movq    %rax, -112(%rbp)      # F
    movq    40(%rbp), %rax
    movq    %rax, -120(%rbp)      # C
    movq    48(%rbp), %rax
    movq    %rax, -128(%rbp)      # D
    movq    56(%rbp), %rax
    movq    %rax, -136(%rbp)      # G

    vxorpd  %ymm15, %ymm15, %ymm15

    # ===================== Phase 1: E = A*B =====================
    movq    -48(%rbp), %r10       # ni
    movq    -56(%rbp), %r11       # nj
    movq    -64(%rbp), %r12       # nk

    # Zero E
    movq    -88(%rbp), %rsi
    movq    %r10, %rcx
    imulq   %r11, %rcx
    movq    %rcx, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lzero1_scalar
.Lzero1_vec:
    vmovupd %ymm15, (%rsi)
    addq    $32, %rsi
    decq    %rax
    jnz     .Lzero1_vec
.Lzero1_scalar:
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lzero1_done
.Lzero1_sloop:
    vmovsd  %xmm15, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lzero1_sloop
.Lzero1_done:

    xorq    %r13, %r13
.Lk1:
    cmpq    %r12, %r13
    jge     .Lk1_done
    xorq    %r14, %r14
.Lj1:
    cmpq    %r11, %r14
    jge     .Lj1_done

    movq    -104(%rbp), %rsi
    movq    %r13, %rax
    imulq   %r11, %rax
    addq    %r14, %rax
    vmovsd  (%rsi,%rax,8), %xmm1

    movq    -96(%rbp), %rdx
    leaq    (%rdx,%r13,8), %rdx

    movq    -88(%rbp), %rcx
    leaq    (%rcx,%r14,8), %rcx

    leaq    (,%r12,8), %r8
    leaq    (,%r11,8), %rbx

    movq    %r10, %r15
    testq   %r15, %r15
    jz      .Lj1_next
.Li1_loop:
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  (%rcx), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx)
    addq    %r8, %rdx
    addq    %rbx, %rcx
    decq    %r15
    jnz     .Li1_loop
.Lj1_next:
    incq    %r14
    jmp     .Lj1
.Lj1_done:
    incq    %r13
    jmp     .Lk1
.Lk1_done:

    # ===================== Phase 2: F = C*D =====================
    movq    -56(%rbp), %r10       # nj
    movq    -72(%rbp), %r11       # nl
    movq    -80(%rbp), %r12       # nm

    # Zero F
    movq    -112(%rbp), %rsi
    movq    %r10, %rcx
    imulq   %r11, %rcx
    movq    %rcx, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lzero2_scalar
.Lzero2_vec:
    vmovupd %ymm15, (%rsi)
    addq    $32, %rsi
    decq    %rax
    jnz     .Lzero2_vec
.Lzero2_scalar:
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lzero2_done
.Lzero2_sloop:
    vmovsd  %xmm15, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lzero2_sloop
.Lzero2_done:

    xorq    %r13, %r13
.Lm2:
    cmpq    %r12, %r13
    jge     .Lm2_done
    xorq    %r14, %r14
.Ll2:
    cmpq    %r11, %r14
    jge     .Ll2_done

    movq    -128(%rbp), %rsi
    movq    %r13, %rax
    imulq   %r11, %rax
    addq    %r14, %rax
    vmovsd  (%rsi,%rax,8), %xmm1

    movq    -120(%rbp), %rdx
    leaq    (%rdx,%r13,8), %rdx

    movq    -112(%rbp), %rcx
    leaq    (%rcx,%r14,8), %rcx

    leaq    (,%r12,8), %r8
    leaq    (,%r11,8), %rbx

    movq    %r10, %r15
    testq   %r15, %r15
    jz      .Ll2_next
.Lj2_loop:
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  (%rcx), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx)
    addq    %r8, %rdx
    addq    %rbx, %rcx
    decq    %r15
    jnz     .Lj2_loop
.Ll2_next:
    incq    %r14
    jmp     .Ll2
.Ll2_done:
    incq    %r13
    jmp     .Lm2
.Lm2_done:

    # ===================== Phase 3: G = E*F =====================
    movq    -48(%rbp), %r10       # ni
    movq    -56(%rbp), %r12       # nj
    movq    -72(%rbp), %r11       # nl

    # Zero G
    movq    -136(%rbp), %rsi
    movq    %r10, %rcx
    imulq   %r11, %rcx
    movq    %rcx, %rax
    shrq    $2, %rax
    testq   %rax, %rax
    jz      .Lzero3_scalar
.Lzero3_vec:
    vmovupd %ymm15, (%rsi)
    addq    $32, %rsi
    decq    %rax
    jnz     .Lzero3_vec
.Lzero3_scalar:
    andq    $3, %rcx
    testq   %rcx, %rcx
    jz      .Lzero3_done
.Lzero3_sloop:
    vmovsd  %xmm15, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lzero3_sloop
.Lzero3_done:

    xorq    %r13, %r13
.Lj3:
    cmpq    %r12, %r13
    jge     .Lj3_done
    xorq    %r14, %r14
.Ll3:
    cmpq    %r11, %r14
    jge     .Ll3_done

    movq    -112(%rbp), %rsi
    movq    %r13, %rax
    imulq   %r11, %rax
    addq    %r14, %rax
    vmovsd  (%rsi,%rax,8), %xmm1

    movq    -88(%rbp), %rdx
    leaq    (%rdx,%r13,8), %rdx

    movq    -136(%rbp), %rcx
    leaq    (%rcx,%r14,8), %rcx

    leaq    (,%r12,8), %r8
    leaq    (,%r11,8), %rbx

    movq    %r10, %r15
    testq   %r15, %r15
    jz      .Ll3_next
.Li3_loop:
    vmovsd  (%rdx), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm3
    vaddsd  (%rcx), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx)
    addq    %r8, %rdx
    addq    %rbx, %rcx
    decq    %r15
    jnz     .Li3_loop
.Ll3_next:
    incq    %r14
    jmp     .Ll3
.Ll3_done:
    incq    %r13
    jmp     .Lj3
.Lj3_done:

    addq    $120, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack, "", @progbits
