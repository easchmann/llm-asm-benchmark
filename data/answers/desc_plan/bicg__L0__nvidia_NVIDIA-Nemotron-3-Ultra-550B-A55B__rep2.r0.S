#include <linux/unistd.h>

.text
.global bicg
.type   bicg, @function
bicg:
    /* ------------------------------------------------------------
     * Prologue: save callee-saved registers
     * ---------------------------------------------------------- */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* ------------------------------------------------------------
     * Argument shuffle into callee-saved registers
     *   RDI = m, RSI = n, RDX = A, RCX = s, R8 = q, R9 = p
     *   7th arg (r) is at 8(%rsp) after the 6 pushes above
     * ---------------------------------------------------------- */
    movq    %rdi, %rbx          /* rbx = m */
    movq    %rsi, %rbp          /* rbp = n */
    movq    %rcx, %r12          /* r12 = s (base) */
    movq    %r9,  %r13          /* r13 = p (base) */
    movq    %r8,  %r14          /* r14 = q (current) */
    movq    %rdx, %r15          /* r15 = A (current row) */
    movq    8(%rsp), %r10       /* r10 = r (current) */

    /* ------------------------------------------------------------
     * Pre-compute constants
     *   r11 = row_stride = m * 8
     *   r9  = s_end    = s + m*8
     *   r8  = s_vec_end = s + (m & ~3)*8
     * ---------------------------------------------------------- */
    leaq    (%rbx,%rbx,4), %r11     /* r11 = m*5 */
    leaq    (%r11,%r11), %r11       /* r11 = m*10 */
    leaq    (%r11,%rbx,2), %r11     /* r11 = m*12 ... simpler: m*8 */
    /* actually just: leaq (%rbx,%rbx,3), %r11; salq $1, %r11 */
    leaq    (%rbx,%rbx,3), %r11     /* r11 = m*4 */
    salq    $1, %r11                /* r11 = m*8 (row_stride in bytes) */

    movq    %r12, %r9               /* r9 = s */
    addq    %r11, %r9               /* r9 = s_end */

    movq    %rbx, %rax
    andq    $-4, %rax               /* m & ~3 */
    salq    $3, %rax                /* *8 */
    movq    %r12, %r8
    addq    %rax, %r8               /* r8 = s_vec_end */

    /* ------------------------------------------------------------
     * Zero-initialize s[0..m-1]
     * ---------------------------------------------------------- */
    vxorpd  %ymm0, %ymm0, %ymm0     /* ymm0 = 0 */
    movq    %r12, %rdx              /* rdx = s cursor */
    .Lzero_vec:
    cmpq    %r8, %rdx
    jge     .Lzero_rem
    vmovupd %ymm0, (%rdx)
    addq    $32, %rdx
    jmp     .Lzero_vec

    .Lzero_rem:
    cmpq    %r9, %rdx
    jge     .Lzero_done
    vmovsd  %xmm0, (%rdx)
    addq    $8, %rdx
    jmp     .Lzero_rem

    .Lzero_done:

    /* ------------------------------------------------------------
     * Outer loop over i = 0 .. n-1
     * ---------------------------------------------------------- */
    movq    %rbp, %rcx              /* rcx = n (loop counter) */
    .Louter:
        /* Broadcast r[i] to ymm0 */
        vbroadcastsd (%r10), %ymm0

        /* Zero q accumulator */
        vxorpd  %ymm1, %ymm1, %ymm1

        /* Inner pointers */
        movq    %r12, %rdx          /* rdx = s cursor */
        movq    %r13, %rsi          /* rsi = p cursor */
        movq    %r15, %rdi          /* rdi = A row cursor */

        /* --------------------------------------------------------
         * Vectorized inner loop (4 doubles per iteration)
         * ------------------------------------------------------ */
        .Lvec_loop:
        cmpq    %r8, %rdx
        jge     .Lvec_done

        vmovupd (%rsi), %ymm2       /* load p[j..j+3] */
        vmovupd (%rdi), %ymm3       /* load A[i*m + j .. +3] */

        vmulpd  %ymm2, %ymm3, %ymm5 /* A * p */
        vaddpd  %ymm5, %ymm1, %ymm1 /* accumulate q */

        vmulpd  %ymm0, %ymm3, %ymm5 /* A * r[i] */
        vmovupd (%rdx), %ymm4       /* load s[j..j+3] */
        vaddpd  %ymm5, %ymm4, %ymm4 /* s += A*r[i] */
        vmovupd %ymm4, (%rdx)       /* store s */

        addq    $32, %rdx
        addq    $32, %rsi
        addq    $32, %rdi
        jmp     .Lvec_loop

        .Lvec_done:
        /* Reduce ymm1 (4 partial sums) to scalar in xmm1 */
        vextractf128 $1, %ymm1, %xmm2
        vaddpd  %xmm2, %xmm1, %xmm1
        vhaddpd %xmm1, %xmm1, %xmm1     /* xmm1[0] = sum of 4 elements */

        /* --------------------------------------------------------
         * Remainder loop (1-3 elements)
         * ------------------------------------------------------ */
        .Lrem_loop:
        cmpq    %r9, %rdx
        jge     .Lrem_done

        /* Try 2 elements */
        leaq    16(%rdx), %rax
        cmpq    %r9, %rax
        jg      .Lrem_single

        /* Two elements */
        vmovupd (%rsi), %xmm2       /* p */
        vmovupd (%rdi), %xmm3       /* A */
        vmulpd  %xmm0, %xmm3, %xmm4 /* r[i] * A (xmm0 has r[i] in both lanes) */
        vmulpd  %xmm2, %xmm3, %xmm5 /* A * p */
        vhaddpd %xmm5, %xmm5, %xmm5 /* sum the two products */
        vaddsd  %xmm5, %xmm1, %xmm1 /* add to q accumulator */
        vmovupd (%rdx), %xmm6       /* load s */
        vaddpd  %xmm4, %xmm6, %xmm6 /* s += r[i]*A */
        vmovupd %xmm6, (%rdx)       /* store s */

        addq    $16, %rdx
        addq    $16, %rsi
        addq    $16, %rdi
        jmp     .Lrem_loop

        .Lrem_single:
        /* Single element */
        vmovsd  (%rsi), %xmm2
        vmovsd  (%rdi), %xmm3
        vmulsd  %xmm0, %xmm3, %xmm4 /* r[i] * A (xmm0[0] = r[i]) */
        vmulsd  %xmm2, %xmm3, %xmm5 /* A * p */
        vaddsd  %xmm5, %xmm1, %xmm1
        vmovsd  (%rdx), %xmm6
        vaddsd  %xmm4, %xmm6, %xmm6
        vmovsd  %xmm6, (%rdx)

        addq    $8, %rdx
        addq    $8, %rsi
        addq    $8, %rdi
        jmp     .Lrem_loop

        .Lrem_done:
        /* Store q[i] */
        vmovsd  %xmm1, (%r14)

        /* Advance outer loop pointers */
        addq    %r11, %r15          /* next row of A */
        addq    $8, %r10            /* next r */
        addq    $8, %r14            /* next q */

        decq    %rcx
        jnz     .Louter

    /* ------------------------------------------------------------
     * Epilogue
     * ---------------------------------------------------------- */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size bicg, .-bicg
