/* atax.S — x86-64 AT&T syntax, GNU assembler */
.globl atax

.text

atax:
    /* System V: m in rdi, n in rsi, A in rdx, x in rcx, y in r8, tmp in r9 */
    
    /* Save x pointer in r10 since we'll clobber rcx in the clear-y loop */
    movq    %rcx, %r10
    
    /* r11 = n & -4 (largest multiple of 4 <= n) */
    movq    %rsi, %r11
    andq    $-4, %r11
    
    /* ---- Clear y[0..n-1] ---- */
    xorl    %eax, %eax         /* eax = 0 */
    xorl    %ecx, %ecx         /* j = 0 */
    
    /* Vector part: clear 4 at a time */
.L_clear_vec:
    cmpq    %r11, %rcx
    jge     .L_clear_scalar
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%rcx,8)
    addq    $4, %rcx
    jmp     .L_clear_vec

.L_clear_scalar:
    cmpq    %rsi, %rcx
    jge     .L_clear_done
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%rcx,8)
    incq    %rcx
    jmp     .L_clear_scalar

.L_clear_done:
    /* Restore x pointer from r10 */
    movq    %r10, %rcx
    
    /* ---- Main loop over rows ---- */
    /* rdi = m (row counter), rdx = A pointer, r9 = tmp pointer */
    /* rcx = x, r8 = y */
    /* Use r10 as column index, r11 for vector threshold, r12 for scratch */
    
.L_row_loop:
    testq   %rdi, %rdi
    jz      .L_done
    
    /* ---- Compute tmp[i] = sum_j A[i][j] * x[j] ---- */
    vxorpd  %ymm4, %ymm4, %ymm4   /* accumulator for vector part */
    xorl    %r10d, %r10d          /* j = 0 */
    
    /* Vector part */
.L_dot_vec:
    cmpq    %r11, %r10
    jge     .L_dot_scalar
    vmovupd (%rdx,%r10,8), %ymm0       /* A[i][j..j+3] */
    vmovupd (%rcx,%r10,8), %ymm1       /* x[j..j+3] */
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    addq    $4, %r10
    jmp     .L_dot_vec

.L_dot_scalar:
    /* horizontal add ymm4 -> scalar in xmm0 */
    vextractf128 $1, %ymm4, %xmm5
    vaddpd  %xmm5, %xmm4, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0   /* scalar sum now in xmm0 */
    
    /* scalar tail for dot product */
    cmpq    %rsi, %r10
    jge     .L_dot_done
.L_dot_tail:
    vmovsd  (%rdx,%r10,8), %xmm1
    vmovsd  (%rcx,%r10,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    cmpq    %rsi, %r10
    jl      .L_dot_tail

.L_dot_done:
    /* store to tmp[i] */
    vmovsd  %xmm0, (%r9)
    /* broadcast scalar to all lanes */
    vbroadcastsd %xmm0, %ymm4   /* ymm4 = s, s, s, s */
    
    /* ---- update y[j] += A[i][j] * s ---- */
    xorl    %r10d, %r10d        /* j=0 */
    
.L_y_vec:
    cmpq    %r11, %r10
    jge     .L_y_scalar
    vmovupd (%rdx,%r10,8), %ymm0       /* A[i][j..j+3] */
    vmulpd  %ymm4, %ymm0, %ymm0        /* * s */
    vmovupd (%r8,%r10,8), %ymm1        /* y[j..j+3] */
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .L_y_vec

.L_y_scalar:
    cmpq    %rsi, %r10
    jge     .L_row_done
.L_y_tail:
    vmovsd  (%rdx,%r10,8), %xmm0
    vmulsd  %xmm4, %xmm0, %xmm0
    vmovsd  (%r8,%r10,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r8,%r10,8)
    incq    %r10
    cmpq    %rsi, %r10
    jl      .L_y_tail

.L_row_done:
    /* advance pointers */
    movq    %rsi, %rax
    shlq    $3, %rax            /* 8*n */
    addq    %rax, %rdx          /* A += 8*n */
    addq    $8, %r9             /* tmp++ */
    decq    %rdi                /* i-- */
    jmp     .L_row_loop

.L_done:
    vzeroupper
    ret
