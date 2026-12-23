/*  FFT implementation for x86-64 (System V ABI)
 *  Computes y[k] = sum_{j=0}^{n-1} x[j] * w(j*k mod n)
 *  where w(m) = tw[m] for m < n/2, else -tw[m-n/2] (w(0)=1 for n=1).
 *  This is a radix-2 decimation-in-time iterative FFT using the provided twiddle factors.
 */

.section .text
.globl fft
.type fft, @function
.align 16
fft:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments in callee-saved registers */
    movq    %rdi, %r12        /* n */
    movq    %rsi, %r13        /* tw */
    movq    %rdx, %r14        /* x */
    movq    %rcx, %r15        /* y */

    /* Allocate temporary buffer on stack: n complex numbers = 16*n bytes, aligned to 32 bytes */
    movq    %r12, %rax
    shlq    $4, %rax          /* 16*n */
    addq    $31, %rax
    andq    $-32, %rax        /* align to 32 */
    subq    %rax, %rsp
    movq    %rsp, %rbx        /* rbx = temp buffer */

    /* ------------------------------------------------------------
     * Bit-reversal permutation: copy x (normal order) -> temp (bit-reversed order)
     * Using O(n) algorithm: rev = 0; for k=0..n-1: copy x[k] -> temp[rev]; update rev.
     * ------------------------------------------------------------ */
    xorq    %r8, %r8          /* k = 0 */
    xorq    %r9, %r9          /* rev = 0 */
    movq    %r12, %r10
    shrq    $1, %r10          /* mask = n/2 (constant) */

bitrev_loop:
    /* copy complex number x[k] -> temp[rev] */
    movq    %r8, %rax
    shlq    $4, %rax          /* k*16 */
    movq    %r9, %r11
    shlq    $4, %r11          /* rev*16 */
    movupd  (%r14,%rax), %xmm0
    movupd  %xmm0, (%rbx,%r11)

    /* update rev for next k */
    movq    %r10, %r11        /* mask = n/2 */
update_rev:
    testq   %r9, %r11
    jz      update_done
    xorq    %r11, %r9
    shrq    $1, %r11
    jmp     update_rev
update_done:
    xorq    %r11, %r9

    incq    %r8
    cmpq    %r12, %r8
    jne     bitrev_loop

    /* ------------------------------------------------------------
     * FFT stages (radix-2 DIT)
     * butterfly = 2,4,8,...,n
     * step = n/butterfly
     * ------------------------------------------------------------ */
    movq    $2, %r8           /* butterfly = 2 */
    movq    %r12, %r9
    shrq    $1, %r9           /* step = n/2 */

stage_loop:
    cmpq    %r12, %r8
    jg      stage_done

    movq    %r8, %r10
    shrq    $1, %r10          /* half = butterfly/2 */
    xorq    %r11, %r11        /* block = 0 */

block_loop:
    cmpq    %r12, %r11
    jge     block_done

    xorq    %rdx, %rdx        /* j = 0 */
    xorq    %rax, %rax        /* twiddle_index = 0 */

j_loop:
    cmpq    %r10, %rdx
    jge     j_done

    /* Load twiddle factor (tw_r, tw_i) */
    movq    %rax, %rcx
    shlq    $4, %rcx          /* twiddle_index * 16 */
    movsd   (%r13,%rcx), %xmm0        /* tw_r */
    movsd   8(%r13,%rcx), %xmm1       /* tw_i */

    /* Compute indices in temp buffer */
    movq    %r11, %rcx
    addq    %rdx, %rcx        /* idx1 = block + j */
    movq    %rcx, %rsi
    addq    %r10, %rsi        /* idx2 = block + j + half */

    /* Load u = temp[idx1], v = temp[idx2] */
    shlq    $4, %rcx          /* idx1 * 16 */
    shlq    $4, %rsi          /* idx2 * 16 */
    movsd   (%rbx,%rcx), %xmm2        /* u_r */
    movsd   8(%rbx,%rcx), %xmm3       /* u_i */
    movsd   (%rbx,%rsi), %xmm4        /* v_r */
    movsd   8(%rbx,%rsi), %xmm5       /* v_i */

    /* Complex multiply: t = v * twiddle */
    movapd  %xmm4, %xmm6
    mulsd   %xmm0, %xmm6                /* v_r * tw_r */
    movapd  %xmm5, %xmm7
    mulsd   %xmm1, %xmm7                /* v_i * tw_i */
    subsd   %xmm7, %xmm6                /* t_r = v_r*tw_r - v_i*tw_i */

    movapd  %xmm4, %xmm7
    mulsd   %xmm1, %xmm7                /* v_r * tw_i */
    movapd  %xmm5, %xmm8
    mulsd   %xmm0, %xmm8                /* v_i * tw_r */
    addsd   %xmm8, %xmm7                /* t_i = v_r*tw_i + v_i*tw_r */

    /* Butterfly: temp[idx1] = u + t; temp[idx2] = u - t */
    movapd  %xmm2, %xmm8
    addsd   %xmm6, %xmm8                /* u_r + t_r */
    movapd  %xmm3, %xmm9
    addsd   %xmm7, %xmm9                /* u_i + t_i */
    movsd   %xmm8, (%rbx,%rcx)
    movsd   %xmm9, 8(%rbx,%rcx)

    subsd   %xmm6, %xmm2                /* u_r - t_r */
    subsd   %xmm7, %xmm3                /* u_i - t_i */
    movsd   %xmm2, (%rbx,%rsi)
    movsd   %xmm3, 8(%rbx,%rsi)

    /* Next j */
    addq    %r9, %rax           /* twiddle_index += step */
    incq    %rdx
    jmp     j_loop

j_done:
    addq    %r8, %r11           /* block += butterfly */
    jmp     block_loop

block_done:
    shlq    $1, %r8             /* butterfly *= 2 */
    shrq    $1, %r9             /* step /= 2 */
    jmp     stage_loop

stage_done:

    /* ------------------------------------------------------------
     * Copy temp (normal order) -> y
     * ------------------------------------------------------------ */
    xorq    %r8, %r8
copy_loop:
    cmpq    %r12, %r8
    jge     copy_done
    movq    %r8, %rax
    shlq    $4, %rax
    movupd  (%rbx,%rax), %xmm0
    movupd  %xmm0, (%r15,%rax)
    incq    %r8
    jmp     copy_loop
copy_done:

    /* Deallocate temporary buffer */
    movq    %r12, %rax
    shlq    $4, %rax
    addq    $31, %rax
    andq    $-32, %rax
    addq    %rax, %rsp

    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size fft, .-fft
