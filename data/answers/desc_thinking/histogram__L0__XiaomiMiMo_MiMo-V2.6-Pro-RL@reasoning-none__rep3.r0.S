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
    
    /* Save nbins and hist pointer to callee-saved registers to manage stack effectively
       (though we don't strictly need stack, we use registers %r8 and %r9 for temp data,
        so we can clobber %r10, %r11 as scratch and keep rdx/rcx if we don't modify them 
        destructively.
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
    /* Reset hist pointer. We can't recover it from rcx now (it points to end).
       We must have saved the original hist pointer.
       Corrections: Let's use %r10 or just reload from the original argument position if we saved it.
       Since this is leaf function, no stack save needed.
       We will calculate the start address: rcx_current - (nbins * 8).
    */
    
    /* Reset hist pointer (Original hist + nbins*8 = current rcx) */
    /* We need original nbins. It was %rdx. Did we modify %rdx? No. */
    /* rcx = rcx - (rdx * 8) */
    lea (%rcx, %rdx, -8), %rcx    /* rcx = current_rcx - (nbins * 8). Correct. */
    
    /* === HISTOGRAM PHASE === */
    
    test %rdi, %rdi
    jz .Lhist_done                /* if n == 0, return */
    
    /* Main loop */
.Lhist_loop:
    mov (%rsi), %r8               /* Load data[i] */
    add $8, %rsi
    
    inc (%rcx, %r8, 8)            /* hist[data[i]]++ */
    
    dec %rdi
    jnz .Lhist_loop
    
.Lhist_done:
    ret
