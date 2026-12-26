    .text
    .globl histogram
    .type histogram, @function
histogram:
    /* Arguments:
       %rdi = n
       %rsi = data
       %rdx = nbins
       %rcx = hist
    */
    
    /* === ZEROING PHASE === */
    
    vpxor %ymm0, %ymm0, %ymm0     /* 256-bit zero register */
    
    mov %rdx, %r8                 /* r8 = nbins (counter for zeroing) */
    
    cmp $4, %r8
    jb .Lzero_scalar_start
    
    /* Zero 4 elements at a time */
    mov %r8, %r9
    shr $2, %r9                   /* r9 = count of 4-element blocks */
    
.Lzero_vec_loop:
    vmovdqu %ymm0, (%rcx)
    add $32, %rcx
    dec %r9
    jnz .Lzero_vec_loop
    
    and $3, %r8                   /* r8 = remainder */
    
.Lzero_scalar_start:
    test %r8, %r8
    jz .Lzero_done
    
.Lzero_scalar_loop:
    movq $0, (%rcx)
    add $8, %rcx
    dec %r8
    jnz .Lzero_scalar_loop
    
.Lzero_done:
    /* Reset hist pointer to the start.
       We moved forward by nbins*8 bytes total. Just subtract nbins*8. */
    mov %rdx, %r9
    shl $3, %r9                   /* r9 = nbins*8 */
    sub %r9, %rcx                 /* rcx = original hist pointer */
    
    /* === HISTOGRAM PHASE === */
    
    test %rdi, %rdi
    jz .Lhist_done                /* if n == 0, return */
    
    /* Main loop */
.Lhist_loop:
    mov (%rsi), %r8               /* Load data[i] */
    add $8, %rsi
    
    incq (%rcx, %r8, 8)           /* hist[data[i]]++ */
    
    dec %rdi
    jnz .Lhist_loop
    
.Lhist_done:
    ret
