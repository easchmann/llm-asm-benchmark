.section .text
.global histogram
.type histogram, @function
histogram:
    /* System V AMD64 calling convention:
     * rdi = n (number of data elements)
     * rsi = data (pointer to input array)
     * rdx = nbins (number of histogram bins)
     * rcx = hist (pointer to output histogram array)
     * All arrays contain 64-bit signed integers (long).
     * Every data[i] is in [0, nbins-1].
     */

    /* Clear histogram bins to zero using AVX2 (32-byte stores = 4 bins) */
    vxorpd      %ymm0, %ymm0, %ymm0     /* ymm0 = 0 */
    movq        %rcx, %r9               /* r9 = hist pointer for clearing */
    movq        %rdx, %rax              /* rax = nbins */
    shrq        $2, %rax                /* rax = nbins / 4 */
    testq       %rax, %rax
    je          .Lclear_remainder

.Lclear_vec_loop:
    vmovdqu     %ymm0, (%r9)            /* Store 4 zero bins */
    addq        $32, %r9                /* Advance by 4*8 = 32 bytes */
    decq        %rax
    jne         .Lclear_vec_loop

.Lclear_remainder:
    andq        $3, %rdx                /* rdx = nbins % 4 */
    testq       %rdx, %rdx
    je          .Lcount_loop

.Lclear_scalar_loop:
    movq        $0, (%r9)               /* Zero one bin */
    addq        $8, %r9
    decq        %rdx
    jne         .Lclear_scalar_loop

    /* Count occurrences: for each data[i], increment hist[data[i]] */
.Lcount_loop:
    testq       %rdi, %rdi              /* Check n */
    jle         .Lreturn

    /* rsi = data pointer, rcx = hist base, rdi = remaining count */

.Lcount_iter:
    movq        (%rsi), %r8             /* r8 = data[i] */
    addq        $8, %rsi                /* Advance data pointer */
    incq        (%rcx, %r8, 8)          /* hist[r8]++ */
    decq        %rdi
    jne         .Lcount_iter

.Lreturn:
    vzeroupper                          /* Clean up AVX state for SSE compatibility */
    ret
.size histogram, .-histogram
