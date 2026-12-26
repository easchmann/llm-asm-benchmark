    .text
    .globl trmv
    .type trmv, @function

trmv:
    /* rdi=n, rsi=L, rdx=x, rcx=y */
    movq    %rdi, %r8          /* r8 = i */
    
row_loop:
    cmpq    %r8, %rdi
    je      done
    
    /* r10 = i + 1 */
    leaq    1(%r8), %r10
    
    /* r11 = r10 & -4 */
    andq    $-4, %r10, %r11
    
    /* Vector part */
    movq    %rsi, %rax         /* rax = &L[i][0] */
    movq    %rdx, %rbx         /* rbx = &x[0] */
    vxorps  %ymm0, %ymm0, %ymm0
    
    xorl    %r9d, %r9d         /* r9 = j = 0 */
    
vec_loop:
    cmpq    %r9, %r11
    jge     vec_done
    
    vmovupd 0(%rax,%r9,8), %ymm1
    vmovupd 0(%rbx,%r9,8), %ymm2
    vmulps  %ymm2, %ymm1, %ymm3
    vaddps  %ymm3, %ymm0, %ymm0
    addq    $4, %r9
    jmp     vec_loop
    
vec_done:
    /* Reduce ymm0 [a,b,c,d] to scalar a+b+c+d */
    vextractf128 $1, %ymm0, %xmm1
    vaddps    %xmm1, %xmm0, %xmm0    /* xmm0 = [a+c, b+d, ...] */
    vshufpd   $1, %xmm0, %xmm1, %xmm1  /* xmm1 = [b+d, a+c, ...] */
    vaddsd    %xmm1, %xmm0, %xmm0     /* xmm0 low = a+b+c+d */
    
    /* Scalar part: j from r11 to i */
    movq    %r11, %r9           /* r9 = j = r11 */
    
scal_loop:
    cmpq    %r9, %r8
    jg      scal_done
    /* xmm0 += L[i][j] * x[j] */
    vmulsd  0(%rax,%r9,8), %xmm2, %xmm2  /* wait, xmm2 needs to be loaded */
    vmulsd  0(%rax,%r9,8), 0(%rbx,%r9,8), %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %r9
    jmp     scal_loop
    
scal_done:
    /* Store y[i] = xmm0 */
    vmovsd  %xmm0, 0(%rcx,%r8,8)
    
    /* Advance to next row */
    leaq    (%rsi,%rdi,8), %rsi   /* rsi += 8*n */
    incq    %r8
    jmp     row_loop

done:
    vzeroupper
    ret
    .size trmv, .-trmv
