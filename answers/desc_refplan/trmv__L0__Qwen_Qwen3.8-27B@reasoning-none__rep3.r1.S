    .text
    .globl trmv
    .type trmv, @function

trmv:
    /* rdi=n, rsi=L, rdx=x, rcx=y */
    movq    %rdi, %r8          /* r8 = i (outer loop counter) */
    
row_loop:
    cmpq    %r8, %rdi
    je      done
    
    /* r10 = i + 1 (number of valid elements in this row) */
    leaq    1(%r8), %r10
    
    /* r11 = r10 & -4 (largest multiple of 4 <= i+1) */
    movq    %r10, %r11
    andq    $-4, %r11
    
    /* rax = pointer to current row of L: &L[i][0] */
    movq    %rsi, %rax
    /* rbx = pointer to start of x: &x[0] */
    movq    %rdx, %rbx
    
    /* Clear accumulator ymm0 */
    vxorps  %ymm0, %ymm0, %ymm0
    
    /* r9 = j for vector loop */
    xorl    %r9d, %r9d
    
vec_loop:
    cmpq    %r9, %r11
    jge     vec_done
    
    /* Load L[i][j..j+3] and x[j..j+3] */
    vmovupd 0(%rax,%r9,8), %ymm1
    vmovupd 0(%rbx,%r9,8), %ymm2
    /* ymm0 += L[i][j..j+3] * x[j..j+3] */
    vmulps  %ymm2, %ymm1, %ymm3
    vaddps  %ymm3, %ymm0, %ymm0
    addq    $4, %r9
    jmp     vec_loop
    
vec_done:
    /* Reduce ymm0 [a,b,c,d] to scalar a+b+c+d in xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddps    %xmm1, %xmm0, %xmm0    /* xmm0 = [a+c, b+d, 0, 0] */
    vshufpd   $0x1, %xmm0, %xmm1, %xmm1  /* xmm1 = [b+d, a+c, 0, 0] */
    vaddsd    %xmm1, %xmm0, %xmm0     /* xmm0 low = a+b+c+d */
    
    /* Scalar part: j from r11 to i (inclusive) */
    movq    %r11, %r9           /* r9 = j = r11 */
    
scal_loop:
    cmpq    %r9, %r8
    jg      scal_done
    /* Load L[i][j] into xmm2, x[j] into xmm3, multiply, add to xmm0 */
    vmovsd  0(%rax,%r9,8), %xmm2
    vmovsd  0(%rbx,%r9,8), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $1, %r9
    jmp     scal_loop
    
scal_done:
    /* Store y[i] = xmm0 */
    vmovsd  %xmm0, 0(%rcx,%r8,8)
    
    /* Advance to next row: rsi += 8*n */
    leaq    (%rsi,%rdi,8), %rsi
    incq    %r8
    jmp     row_loop

done:
    vzeroupper
    ret
    .size trmv, .-trmv
