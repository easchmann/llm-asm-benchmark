/* FFT implementation in x86-64 assembly (SSE2/AVX) */
.section .text
.globl fft
.type fft, @function
fft:
    /* Save callee-saved registers */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Arguments: rdi=n, rsi=tw, rdx=x, rcx=y */
    movq    %rdi, %r12        /* n */
    movq    %rsi, %r14        /* tw */
    movq    %rdx, %r11        /* x (source) */
    movq    %rcx, %r15        /* y (dest / working array) */

    /* Special case n == 1: just copy x to y */
    cmpq    $1, %r12
    jne     n_not_1
    vmovupd (%r11), %xmm0
    vmovupd %xmm0, (%r15)
    jmp     done

n_not_1:
    /* Compute log2(n) */
    movq    %r12, %rax
    bsrq    %rax, %r13        /* r13 = log2(n) */

    /* ---------- Bit-reversal permutation: copy x -> y in bit-reversed order ---------- */
    xorq    %r8, %r8          /* i = 0 */
bitrev_loop:
    cmpq    %r8, %r12
    jge     bitrev_done       /* if i >= n, done */

    /* Compute rev = bit_reverse(i, log2n) */
    movq    %r8, %rax         /* temp copy of i */
    xorq    %r9, %r9          /* rev = 0 */
    movq    %r13, %r10        /* bit counter */
    testq   %r10, %r10
    jz      bitrev_inner_done
bitrev_inner:
    shlq    $1, %r9
    movq    %rax, %rcx
    andq    $1, %rcx
    orq     %rcx, %r9
    shrq    $1, %rax
    decq    %r10
    jnz     bitrev_inner
bitrev_inner_done:

    /* Load x[2*i] and store to y[2*rev] */
    leaq    (%r8,%r8), %rax   /* 2*i */
    vmovupd (%r11, %rax, 8), %xmm0
    leaq    (%r9,%r9), %rcx   /* 2*rev */
    vmovupd %xmm0, (%r15, %rcx, 8)

    incq    %r8
    jmp     bitrev_loop
bitrev_done:

    /* ---------- FFT stages (radix-2 DIT, in-place on y) ---------- */
    movq    $2, %rbx          /* m = 2 (butterfly size) */
    movq    %r12, %r8
    shrq    $1, %r8           /* step = n/2 */

stage_loop:
    cmpq    %rbx, %r12
    jl      stage_done        /* if m > n, all stages done */

    movq    %rbx, %rbp
    shrq    $1, %rbp          /* half_m = m/2 */

    xorq    %r9, %r9          /* j = 0 */
j_loop:
    cmpq    %rbp, %r9
    jge     j_loop_done       /* if j >= half_m, next stage */

    /* Compute twiddle factor index: idx = j * step */
    movq    %r9, %rax
    imulq   %r8, %rax         /* idx = j * step */

    /* Load twiddle factor w = (c, d) from tw[idx] (idx < n/2 always) */
    leaq    (%rax,%rax), %rcx /* 2*idx */
    vmovupd (%r14, %rcx, 8), %xmm6   /* xmm6 = [c, d] */

    /* Broadcast c and d */
    vmovddup %xmm6, %xmm7            /* xmm7 = [c, c] */
    vunpckhpd %xmm6, %xmm6, %xmm8    /* xmm8 = [d, d] */

    /* ---------- Process blocks ---------- */
    xorq    %r10, %r10       /* k = 0 */
k_loop:
    cmpq    %r12, %r10
    jge     k_loop_done      /* if k >= n, done with this j */

    /* Offsets for u = k+j and v = k+j+half_m */
    leaq    (%r9,%r9), %rdx          /* 2*j */
    leaq    (%r10,%r10), %rcx        /* 2*k */
    addq    %rdx, %rcx               /* 2*(k+j) = u_idx*2 */
    vmovupd (%r15, %rcx, 8), %xmm0   /* u */

    leaq    (%rbp,%rbp), %rsi        /* 2*half_m = m */
    leaq    (%rcx,%rsi), %rsi        /* 2*(k+j+half_m) = v_idx*2 */
    vmovupd (%r15, %rsi, 8), %xmm1   /* v */

    /* --- Complex multiplication: t = w * v (xmm1) --- */
    /* xmm7 = [c,c], xmm8 = [d,d], xmm1 = [vr,vi] */
    vmulpd  %xmm7, %xmm1, %xmm4      /* [vr*c, vi*c] */
    vmulpd  %xmm8, %xmm1, %xmm5      /* [vr*d, vi*d] */
    vpermilpd $1, %xmm5, %xmm9       /* [vi*d, vr*d] */
    vsubpd  %xmm9, %xmm4, %xmm10     /* [vr*c - vi*d, vi*c - vr*d] */
    vpermilpd $1, %xmm4, %xmm9       /* [vi*c, vr*c] */
    vaddpd  %xmm9, %xmm5, %xmm4      /* [vi*c + vr*d, vr*c + vi*d] */
    vunpcklpd %xmm10, %xmm4, %xmm4   /* xmm4 = [real, imag] = t */

    /* --- Butterfly --- */
    vsubpd  %xmm4, %xmm0, %xmm1      /* v' = u - t */
    vaddpd  %xmm4, %xmm0, %xmm0      /* u' = u + t */

    /* --- Store results --- */
    vmovupd %xmm0, (%r15, %rcx, 8)
    vmovupd %xmm1, (%r15, %rsi, 8)

    addq    %rbx, %r10               /* k += m */
    jmp     k_loop
k_loop_done:

    incq    %r9
    jmp     j_loop
j_loop_done:

    /* Next stage: double m, halve step */
    addq    %rbx, %rbx
    shrq    $1, %r8
    jmp     stage_loop

stage_done:
done:
    /* Restore registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size fft, .-fft
