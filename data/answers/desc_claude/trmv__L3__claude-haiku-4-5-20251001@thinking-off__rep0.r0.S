.globl trmv

.text
trmv:
    /* Arguments (System V AMD64 ABI):
       rdi = n (long)
       rsi = L (const double *)
       rdx = x (const double *)
       rcx = y (double *)
    */
    
    /* We'll compute y = L * x where L is lower triangular */
    
    test    %rdi, %rdi       /* Check if n <= 0 */
    jle     .Lreturn
    
    xor     %r8, %r8        /* i = 0 (row counter) */
    
.Lrow_loop:
    cmp     %r8, %rdi       /* if i >= n, done */
    jle     .Lreturn
    
    /* Compute y[i] = sum of L[i,j] * x[j] for j = 0..i */
    vxorpd  %xmm0, %xmm0, %xmm0   /* sum = 0.0 */
    xor     %r9, %r9        /* j = 0 (column counter) */
    
.Linner_loop:
    cmp     %r9, %r8        /* if j > i, exit inner loop */
    jl      .Linner_loop_exit
    
    /* Load L[i,j] = L[i*n + j] */
    mov     %r8, %r10
    imul    %rdi, %r10      /* r10 = i*n */
    add     %r9, %r10       /* r10 = i*n + j */
    vmovsd  (%rsi,%r10,8), %xmm1  /* xmm1 = L[i,j] */
    
    /* Load x[j] */
    vmovsd  (%rdx,%r9,8), %xmm2   /* xmm2 = x[j] */
    
    /* Multiply and accumulate */
    vmulsd  %xmm1, %xmm2, %xmm2   /* xmm2 = L[i,j] * x[j] */
    vaddsd  %xmm2, %xmm0, %xmm0   /* sum += L[i,j] * x[j] */
    
    inc     %r9             /* j++ */
    jmp     .Linner_loop
    
.Linner_loop_exit:
    /* Store y[i] = sum */
    vmovsd  %xmm0, (%rcx,%r8,8)
    
    inc     %r8             /* i++ */
    jmp     .Lrow_loop
    
.Lreturn:
    ret
