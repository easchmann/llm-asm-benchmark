.global trmv
.text

trmv:
    /* rdi = n, rsi = L, rdx = x, rcx = y */
    test    %rdi, %rdi
    jle     .L_end
    
    xorq    %r8, %r8            /* i = 0 */
    
.L_loop_i:
    cmp     %rdi, %r8
    jge     .L_end
    
    /* compute y[i] = sum of L[i*n+j] * x[j] for j = 0..i */
    xorq    %r9, %r9            /* j = 0 */
    xorpd   %xmm0, %xmm0        /* accumulator = 0.0 */
    
    movq    %r8, %r10
    imulq   %rdi, %r10          /* r10 = i*n (base offset for row i) */
    
.L_loop_j:
    cmp     %r8, %r9
    jg      .L_store_result
    
    /* Load L[i*n + j] and x[j], multiply and accumulate */
    movsd   (%rsi,%r10,8), %xmm1    /* xmm1 = L[i*n + j] */
    mulsd   (%rdx,%r9,8), %xmm1     /* xmm1 *= x[j] */
    addsd   %xmm1, %xmm0            /* accumulator += xmm1 */
    
    incq    %r9
    incq    %r10                     /* advance to next column in row */
    jmp     .L_loop_j
    
.L_store_result:
    /* y[i] = accumulator */
    movsd   %xmm0, (%rcx,%r8,8)
    
    incq    %r8
    jmp     .L_loop_i
    
.L_end:
    ret
