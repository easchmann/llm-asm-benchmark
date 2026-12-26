#include <sys/asm.h>

/*
 * void prefix_sum(long n, const long *a, long *out)
 * RDI = n (count)
 * RSI = a (input array)
 * RDX = out (output array)
 */
.text
.balign 32
.type prefix_sum, @function
.globl prefix_sum

prefix_sum:
    /* ---------- prologue -------------------------------------------------- */
    pushq   %rbp
    movq    %rsp, %rbp

    /* ---------- registers -------------------------------------------------
     * RDI  - n (remaining count)
     * RSI  - src pointer (a)
     * RDX  - dst pointer (out)
     * RAX  - running sum (scalar / horizontal accumulator)
     * XMM0 - vector accumulator (4 x 64-bit)
     * RCX  - loop counter (n/4)
     * R8   - tail pointer (end of vector-aligned region)
     * R9   - temporary
     * XMM1-XMM3 - load temporaries
     * ---------------------------------------------------------------- */

    /* running scalar sum = 0 */
    xorq    %rax, %rax

    /* vector accumulator = 0 */
    vxorpd  %xmm0, %xmm0, %xmm0

    /* if n < 4 handle with scalar loop */
    cmpq    $3, %rdi
    jbe     .L_tail_scalar

    /* ---------------------------------------------------------------
     * Align destination to 32-byte boundary for aligned stores.
     * We process misaligned leading elements one by one until
     * RDX is 32-byte aligned or we run out of elements.
     * --------------------------------------------------------------- */
.L_align_loop:
    testq   $31, %rdx
    jz      .L_aligned
    /* scalar step */
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .L_align_loop
    jmp     .L_tail_scalar          /* n exhausted during alignment */

.L_aligned:
    /* ---------------------------------------------------------------
     * Main vector loop: process 4 elements (32 bytes) per iteration.
     * We use a sliding-window prefix-sum technique with vpslldq /
     * vpaddq to propagate carries inside the vector.
     * --------------------------------------------------------------- */
    movq    %rdi, %rcx
    shrq    $2, %rcx                /* rcx = n / 4 */
    testq   %rcx, %rcx
    jz      .L_tail_scalar

    /* precompute end pointer for aligned region */
    leaq    (%rsi,%rcx,8), %r8      /* r8 = a + 4*rcx (end of vector region) */

.L_vec_loop:
    /* load 4 int64 from memory */
    vmovdqu (%rsi), %xmm1           /* unaligned load ok for source */
    addq    $32, %rsi

    /* add running vector accumulator */
    vpaddq  %xmm0, %xmm1, %xmm1

    /* inclusive scan inside xmm1:
     *   xmm1 = [a0, a1, a2, a3]
     * after steps -> [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]  */
    vmovdqa %xmm1, %xmm2
    vpslldq $8, %xmm2, %xmm2        /* shift left 8 bytes (one qword) */
    vpaddq  %xmm2, %xmm1, %xmm1

    vmovdqa %xmm1, %xmm2
    vpslldq $16, %xmm2, %xmm2       /* shift left 16 bytes (two qwords) */
    vpaddq  %xmm2, %xmm1, %xmm1

    /* store inclusive scan results */
    vmovdqa %xmm1, (%rdx)           /* aligned store */
    addq    $32, %rdx

    /* broadcast last element of xmm1 to become new vector accumulator */
    vpextrq $3, %xmm1, %r9d         /* extract lane 3 (last qword) */
    vpinsrq $0, %r9, %xmm0, %xmm0   /* insert into lane 0 */
    vpshufd $0x00, %xmm0, %xmm0     /* broadcast to all 4 lanes */

    /* loop */
    cmpq    %rsi, %r8
    jne     .L_vec_loop

    /* ---------------------------------------------------------------
     * Horizontal add of vector accumulator into scalar sum (RAX).
     * xmm0 = [last, last, last, last] -> extract once.
     * --------------------------------------------------------------- */
    vpextrq $0, %xmm0, %r9
    addq    %r9, %rax

    /* ---------------------------------------------------------------
     * Tail: process remaining 0-3 elements scalar.
     * --------------------------------------------------------------- */
.L_tail_scalar:
    testq   %rdi, %rdi
    jz      .L_done

    /* rcx holds original n/4, compute remainder */
    andq    $3, %rdi                /* rdi = n % 4 */
    jz      .L_done

.L_scalar_loop:
    addq    (%rsi), %rax
    movq    %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .L_scalar_loop

.L_done:
    /* ---------- epilogue -------------------------------------------------- */
    popq    %rbp
    ret

.size prefix_sum, .-prefix_sum
