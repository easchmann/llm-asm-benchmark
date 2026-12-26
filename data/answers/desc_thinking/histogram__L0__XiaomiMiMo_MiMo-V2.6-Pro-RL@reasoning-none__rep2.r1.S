    .globl histogram
    .text
    .align 16
    .type histogram, @function
histogram:
    # %rdi: n, %rsi: data, %rdx: nbins, %rcx: hist

    vpxor   %ymm8, %ymm8, %ymm8

    # --- Zero hist[0..nbins-1] ---
    movq    %rdx, %rax
    shrq    $2, %rax
    je      .init_tail
    movq    %rax, %r8
    shlq    $5, %r8
    xorl    %r9d, %r9d
.init_vec_loop:
    vmovdqu %ymm8, (%rcx,%r9)
    addq    $32, %r9
    cmpq    %r9, %r8
    ja      .init_vec_loop

.init_tail:
    movq    %rdx, %rax
    andq    $3, %rax
    je      .init_done
    movq    %rdx, %r8
    subq    %rax, %r8
.init_scalar_loop:
    movq    $0, (%rcx,%r8,8)
    addq    $1, %r8
    decq    %rax
    jnz     .init_scalar_loop

.init_done:
    # --- Histogram ---
    testq   %rdi, %rdi
    jz      .done

    movq    %rdi, %r9
    shrq    $2, %rdi
    je      .hist_tail

.hist_vec_loop:
    vmovdqu (%rsi), %ymm1
    vpextrq $0, %xmm1, %rax
    vpextrq $1, %xmm1, %rdx
    vextracti128 $1, %ymm1, %xmm2
    vpextrq $0, %xmm2, %r8
    vpextrq $1, %xmm2, %r11

    addq    $1, (%rcx,%rax,8)
    addq    $1, (%rcx,%rdx,8)
    addq    $1, (%rcx,%r8,8)
    addq    $1, (%rcx,%r11,8)

    addq    $32, %rsi
    decq    %rdi
    jnz     .hist_vec_loop

.hist_tail:
    andq    $3, %r9
    jz      .done

.hist_scalar_loop:
    movq    (%rsi), %rax
    addq    $1, (%rcx,%rax,8)
    addq    $8, %rsi
    decq    %r9
    jnz     .hist_scalar_loop

.done:
    vzeroupper
    ret
