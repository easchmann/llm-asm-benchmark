/* histogram function */
.text
.globl histogram
histogram:
    /* rdi = n, rsi = data, rdx = nbins, rcx = hist */

    /* ---- Zero out hist ---- */
    vpxor %ymm0, %ymm0, %ymm0         /* zero vector (AVX2) */

    movq %rdx, %r8                    /* r8 = nbins */
    movq %rdx, %r9
    shrq $2, %r9                      /* r9 = nbins / 4 (full 4‑long blocks) */

    movq %rcx, %r10                   /* r10 = hist pointer for zeroing */

    testq %r9, %r9
    jz   .Lzero_tail                  /* no full blocks */

.Lzero_loop:
    vmovdqu %ymm0, (%r10)             /* store 32 bytes (4 longs) */
    addq $32, %r10
    decq %r9
    jnz  .Lzero_loop

.Lzero_tail:
    movq %r8, %rax
    andq $3, %rax                     /* rax = nbins % 4 */
    testq %rax, %rax
    jz   .Lzero_done

.Lzero_tail_loop:
    movq $0, (%r10)
    addq $8, %r10
    decq %rax
    jnz  .Lzero_tail_loop

.Lzero_done:

    /* ---- Count occurrences ---- */
    /* Save callee‑saved registers we will use */
    push %rbx
    push %r12
    push %r13

    movq %rdi, %r8                    /* r8 = n */
    movq %r8, %r9
    shrq $2, %r9                      /* r9 = n / 4 (full groups) */
    movq %r8, %r10
    andq $3, %r10                     /* r10 = n % 4 (tail) */

    testq %r9, %r9
    jz   .Lcount_tail

.Lcount_loop:
    /* Load 4 data elements */
    movq (%rsi), %rax
    movq 8(%rsi), %rbx
    movq 16(%rsi), %r12
    movq 24(%rsi), %r13

    /* Increment each corresponding histogram bin */
    incq (%rcx,%rax,8)
    incq (%rcx,%rbx,8)
    incq (%rcx,%r12,8)
    incq (%rcx,%r13,8)

    addq $32, %rsi                    /* advance data pointer */
    decq %r9
    jnz  .Lcount_loop

.Lcount_tail:
    testq %r10, %r10
    jz   .Lcount_done

.Lcount_tail_loop:
    movq (%rsi), %rax
    incq (%rcx,%rax,8)
    addq $8, %rsi
    decq %r10
    jnz  .Lcount_tail_loop

.Lcount_done:
    pop %r13
    pop %r12
    pop %rbx
    ret
