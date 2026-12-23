/* FFT implementation in x86-64 assembly (AVX2) */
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

    /* Compute log2(n) */
    movq    %r12, %rax
    bsrq    %rax, %r13        /* r13 = log2(n) */

    /* ---------- Bit-reversal permutation: copy x -> y in bit-reversed order ---------- */
    xorq    %r8, %r8          /* i = 0 */
bitrev_loop:
    cmpq    %r8, %r12
    jge     bitrev_done

    /* Compute rev = bit_reverse(i, log2n) */
    movq    %r8, %rax         /* temp copy of i */
    xorq    %r9, %r9          /* rev = 0 */
    movq    %r13, %r10        /* bit counter */
bitrev_inner:
    shlq    $1, %r9
    movq    %rax, %rcx
    andq    $1, %rcx
    orq     %rcx, %r9
    shrq    $1, %rax
    decq    %r10
    jnz     bitrev_inner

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
    movq    %r12, %r11
    shrq    $1, %r11          /* r11 = n/2 (for twiddle sign) */

stage_loop:
    cmpq    %rbx, %r12
    jl      stage_done        /* if m > n, all stages done */

    movq    %rbx, %rbp
    shrq    $1, %rbp          /* half_m = m/2 */

    xorq    %r9, %r9          /* j = 0 */
j_loop:
    cmpq    %r9, %rbp
    jl      j_loop_done       /* if j >= half_m, next stage */

    /* Compute twiddle factor index: idx = j * step */
    movq    %r9, %rax
    imulq   %r8, %rax         /* idx = j * step */

    /* Load twiddle factor w = (c, d) */
    cmpq    %rax, %r11
    jle     twiddle_neg       /* if idx >= n/2, use negative */
    /* positive: w = tw[idx] */
    leaq    (%rax,%rax), %rcx /* 2*idx */
    vmovupd (%r14, %rcx, 8), %xmm6
    jmp     twiddle_done
twiddle_neg:
    /* negative: w = -tw[idx - n/2] */
    subq    %r11, %rax
    leaq    (%rax,%rax), %rcx
    vmovupd (%r14, %rcx, 8), %xmm6
    vxorpd  %xmm7, %xmm7, %xmm7
    vsubpd  %xmm6, %xmm7, %xmm6   /* negate */
twiddle_done:
    /* xmm6 = [c, d] */
    vmovddup %xmm6, %xmm7            /* xmm7 = [c, c] */
    vshufpd  $1, %xmm6, %xmm6, %xmm8 /* xmm8 = [d, d] */

    /* ---------- Process blocks in pairs ---------- */
    xorq    %r10, %r10       /* k = 0 */
    movq    %r12, %rax
    subq    %rbx, %rax       /* rax = n - m (limit for pair loop) */

block_pair_loop:
    cmpq    %r10, %rax
    jle     block_pair_done  /* if k >= n-m, exit pair loop */

    /* Offsets for block0 (k) and block1 (k+m) */
    leaq    (%r9,%r9), %rdx          /* 2*j */
    leaq    (%r10,%r10), %rcx        /* 2*k */
    addq    %rdx, %rcx               /* base0_u = 2*(k+j) */
    vmovupd (%r15, %rcx, 8), %xmm0   /* u0 */

    leaq    (%rcx,%rbx), %rsi        /* base0_v = base0_u + m */
    vmovupd (%r15, %rsi, 8), %xmm1   /* v0 */

    leaq    (%rbx,%rbx), %rdi        /* 2*m */
    leaq    (%rcx,%rdi), %rdi        /* base1_u = 2*(k+m+j) */
    vmovupd (%r15, %rdi, 8), %xmm2   /* u1 */

    leaq    (%rdi,%rbx), %rax        /* base1_v = base1_u + m */
    vmovupd (%r15, %rax, 8), %xmm3   /* v1 */

    /* --- Complex multiplication: t0 = w * v0 (xmm1) --- */
    vmulpd  %xmm7, %xmm1, %xmm4      /* [v0_re*c, v0_im*c] */
    vmulpd  %xmm8, %xmm1, %xmm5      /* [v0_re*d, v0_im*d] */
    vshufpd $1, %xmm5, %xmm5, %xmm9  /* [v0_im*d, v0_re*d] */
    vsubpd  %xmm9, %xmm4, %xmm10     /* [t0_re, ...] */
    vshufpd $1, %xmm4, %xmm4, %xmm9  /* [v0_im*c, v0_re*c] */
    vaddpd  %xmm9, %xmm5, %xmm4      /* [t0_im, ...] */
    vunpcklpd %xmm4, %xmm10, %xmm4   /* xmm4 = [t0_re, t0_im] */

    /* --- Complex multiplication: t1 = w * v1 (xmm3) --- */
    vmulpd  %xmm7, %xmm3, %xmm5
    vmulpd  %xmm8, %xmm3, %xmm9
    vshufpd $1, %xmm9, %xmm9, %xmm10
    vsubpd  %xmm10, %xmm5, %xmm11
    vshufpd $1, %xmm5, %xmm5, %xmm10
    vaddpd  %xmm10, %xmm9, %xmm5
    vunpcklpd %xmm5, %xmm11, %xmm5   /* xmm5 = [t1_re, t1_im] */

    /* --- Butterfly --- */
    vsubpd  %xmm4, %xmm0, %xmm1      /* v0' = u0 - t0 */
    vaddpd  %xmm4, %xmm0, %xmm0      /* u0' = u0 + t0 */
    vsubpd  %xmm5, %xmm2, %xmm3      /* v1' = u1 - t1 */
    vaddpd  %xmm5, %xmm2, %xmm2      /* u1' = u1 + t1 */

    /* --- Store results --- */
    vmovupd %xmm0, (%r15, %rcx, 8)
    vmovupd %xmm1, (%r15, %rsi, 8)
    vmovupd %xmm2, (%r15, %rdi, 8)
    vmovupd %xmm3, (%r15, %rax, 8)

    addq    %rbx, %r10
    addq    %rbx, %r10               /* k += 2*m */
    jmp     block_pair_loop

block_pair_done:
    /* ---------- Process last block if nblocks is odd ---------- */
    cmpq    %r10, %r12
    jle     block_single_done        /* if k >= n, no single block */

    /* Single block at k */
    leaq    (%r9,%r9), %rdx          /* 2*j */
    leaq    (%r10,%r10), %rcx        /* 2*k */
    addq    %rdx, %rcx               /* base0_u */
    vmovupd (%r15, %rcx, 8), %xmm0   /* u0 */
    leaq    (%rcx,%rbx), %rsi        /* base0_v */
    vmovupd (%r15, %rsi, 8), %xmm1   /* v0 */

    /* t0 = w * v0 */
    vmulpd  %xmm7, %xmm1, %xmm4
    vmulpd  %xmm8, %xmm1, %xmm5
    vshufpd $1, %xmm5, %xmm5, %xmm9
    vsubpd  %xmm9, %xmm4, %xmm10
    vshufpd $1, %xmm4, %xmm4, %xmm9
    vaddpd  %xmm9, %xmm5, %xmm4
    vunpcklpd %xmm4, %xmm10, %xmm4

    /* Butterfly */
    vsubpd  %xmm4, %xmm0, %xmm1      /* v0' */
    vaddpd  %xmm4, %xmm0, %xmm0      /* u0' */

    vmovupd %xmm0, (%r15, %rcx, 8)
    vmovupd %xmm1, (%r15, %rsi, 8)

block_single_done:

    incq    %r9
    jmp     j_loop

j_loop_done:
    /* Next stage: double m, halve step */
    addq    %rbx, %rbx
    shrq    $1, %r8
    jmp     stage_loop

stage_done:
    /* Restore registers and return */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size fft, .-fft
