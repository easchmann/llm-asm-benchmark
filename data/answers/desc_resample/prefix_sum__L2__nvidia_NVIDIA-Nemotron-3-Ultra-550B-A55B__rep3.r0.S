/* prefix_sum.S - Inclusive prefix sum (scan) for int64 array */
/* void prefix_sum(long n, const long *a, long *out) */
/* System V AMD64 ABI: n=RDI, a=RSI, out=RDX */

    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
    .align  16

prefix_sum:
    /* Arguments:
     *   rdi = n (count)
     *   rsi = a (input pointer)
     *   rdx = out (output pointer)
     */

    /* Compute loop count (n/4) and tail count (n%4) */
    mov     %rdi, %rcx            /* rcx = n */
    shr     $2, %rcx              /* rcx = n / 4 (vector iterations) */
    and     $3, %rdi              /* rdi = n % 4 (scalar tail count) */

    /* Initialize carry vector to zero (broadcasted to 4 lanes) */
    vxorps  %ymm2, %ymm2, %ymm2   /* ymm2 = [0,0,0,0] */

    test    %rcx, %rcx
    jz      .L_tail               /* Skip vector loop if n < 4 */

.L_vector_loop:
    /* Load 4 elements (32 bytes) */
    vmovdqu (%rsi), %ymm0         /* ymm0 = [a0, a1, a2, a3] */

    /* ---- Local Inclusive Scan (4 elements) ---- */
    /* Stride 1: add adjacent pairs within 128-bit lanes */
    vpsrldq $8, %ymm0, %ymm1      /* ymm1 = [0, a0, 0, a2] */
    vpaddq  %ymm1, %ymm0, %ymm0   /* ymm0 = [a0, a0+a1, a2, a2+a3] */

    /* Combine lanes: propagate sum of first lane (a0+a1) to second lane */
    vextracti128 $0, %ymm0, %xmm1     /* xmm1 = low lane [a0, a0+a1] */
    vpermilpd  $3, %xmm1, %xmm1       /* xmm1 = [a0+a1, a0+a1] (broadcast high qword) */
    vxorps     %ymm1, %ymm1, %ymm1    /* ymm1 = 0 */
    vinserti128 $1, %xmm1, %ymm1, %ymm1 /* ymm1 = [0, 0, a0+a1, a0+a1] */
    vpaddq     %ymm1, %ymm0, %ymm0    /* ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] */

    /* ---- Add Carry from previous chunk ---- */
    vpaddq  %ymm2, %ymm0, %ymm0       /* Add broadcasted carry */

    /* Store result */
    vmovdqu %ymm0, (%rdx)

    /* ---- Update Carry for next chunk (last element of current result) ---- */
    vextracti128 $1, %ymm0, %xmm1     /* xmm1 = high lane [sum2, sum3] */
    vpermilpd  $3, %xmm1, %xmm1       /* xmm1 = [sum3, sum3] (broadcast last element) */
    vpbroadcastq %xmm1, %ymm2         /* ymm2 = [sum3, sum3, sum3, sum3] */

    /* Advance pointers */
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .L_vector_loop

.L_tail:
    /* Handle remaining 0-3 elements scalar */
    test    %rdi, %rdi
    jz      .L_done

    /* Extract scalar carry from ymm2 (low 64 bits of low lane) */
    vmovq   %xmm2, %rax               /* rax = carry */

.L_scalar_loop:
    mov     (%rsi), %r8               /* Load element */
    add     %rax, %r8                 /* Add carry */
    mov     %r8, (%rdx)               /* Store result */
    mov     %r8, %rax                 /* New carry = result */
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jnz     .L_scalar_loop

.L_done:
    vzeroupper                        /* Clean upper YMM state for ABI */
    ret

    .size   prefix_sum, .-prefix_sum
