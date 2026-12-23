.section .text
.globl fft
.type fft, @function
fft:
    /* Prologue: save callee-saved registers */
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    /* Save arguments */
    mov %rdi, %r8          /* n */
    /* %rsi = tw */
    /* %rdx = x */
    /* %rcx = y */

    /* ============================================================
     * Bit-reversal permutation
     * ============================================================ */
    bsr %r8, %rax          /* bits = log2(n) */
    xor %r9, %r9           /* i = 0 */
perm_loop:
    cmp %r9, %r8
    jge perm_done

    mov %r9, %r10          /* temp = i */
    xor %r11, %r11         /* r = 0 */
    mov %rax, %rdi         /* b = bits (use %rdi as counter) */
rev_loop:
    test %rdi, %rdi
    jz rev_done
    shl %r11               /* r <<= 1 */
    mov %r10, %rax
    and $1, %rax           /* extract LSB of temp */
    or %rax, %r11          /* r |= LSB */
    shr %r10               /* temp >>= 1 */
    dec %rdi
    jnz rev_loop
rev_done:
    /* Load x[2*i] and x[2*i+1] (128-bit) */
    mov %r9, %rax
    shl $4, %rax           /* i * 16 */
    movupd (%rdx, %rax), %xmm0
    /* Store to y[2*r] */
    mov %r11, %rax
    shl $4, %rax           /* r * 16 */
    movupd %xmm0, (%rcx, %rax)

    inc %r9
    jmp perm_loop
perm_done:

    /* ============================================================
     * FFT stages
     * ============================================================ */
    mov $2, %r9            /* len = 2 */
stage_loop:
    cmp %r9, %r8
    jg stage_done

    /* half = len/2 */
    mov %r9, %r10
    shr %r10               /* half */
    /* step = n/len */
    mov %r8, %rax
    xor %rdx, %rdx
    div %r9                /* rax = step */
    mov %rax, %r11         /* step */

    /* step16 = step * 16 */
    mov %r11, %r15
    shl $4, %r15           /* step16 */

    /* Special case: len == 2 (half == 1) */
    cmp $1, %r10
    je handle_len2

    /* ------------------------------------------------------------
     * len >= 4: process two butterflies per iteration (AVX2)
     * ------------------------------------------------------------ */
    /* j_count = half/2 */
    mov %r10, %rbx
    shr %rbx               /* j_count */

    /* len16 = len * 16 */
    mov %r9, %rax
    shl $4, %rax
    mov %rax, %rdi         /* len16 (in %rdi, caller-saved) */

    /* s = 0 */
    xor %r12, %r12

    /* a_ptr = y, b_ptr = y + half*16 */
    mov %rcx, %r13         /* a_ptr */
    mov %rcx, %r14         /* b_ptr */
    mov %r10, %rax         /* half */
    shl $4, %rax           /* half16 */
    add %rax, %r14         /* b_ptr += half16 */

s_loop:
    cmp %r12, %r8
    jge s_loop_done

    /* Inner loop over j (two at a time) */
    mov %rbx, %rdx         /* j_inner_count = half/2 */
    mov %rsi, %rax         /* tw_ptr = tw */

j_loop:
    test %rdx, %rdx
    jz j_loop_done

    /* Load two complexes from a and b */
    vmovupd (%r13), %ymm0          /* a0, a1 */
    vmovupd (%r14), %ymm1          /* b0, b1 */

    /* Load twiddle factors for j and j+1 */
    vmovupd (%rax), %xmm2          /* first twiddle (wr0, wi0) */
    vmovupd (%rax, %r15), %xmm3    /* second twiddle (wr1, wi1) */
    vinsertf128 $1, %xmm3, %ymm2, %ymm4   /* ymm4 = [wr0, wi0, wr1, wi1] */

    /* Complex multiplication: (wr,wi) * (br,bi) */
    vmovsldup %ymm4, %ymm5         /* wr */
    vmovshdup %ymm4, %ymm6         /* wi */
    vmovsldup %ymm1, %ymm7         /* br */
    vmovshdup %ymm1, %ymm8         /* bi */

    /* tr = wr*br - wi*bi */
    vmulpd %ymm7, %ymm5, %ymm9
    vmulpd %ymm8, %ymm6, %ymm10
    vsubpd %ymm10, %ymm9, %ymm9    /* ymm9 = tr (duplicated) */

    /* ti = wr*bi + wi*br */
    vmulpd %ymm8, %ymm5, %ymm10
    vmulpd %ymm7, %ymm6, %ymm11
    vaddpd %ymm11, %ymm10, %ymm10  /* ymm10 = ti (duplicated) */

    /* Interleave tr and ti -> [tr0, ti0, tr1, ti1] */
    vunpcklpd %ymm10, %ymm9, %ymm11

    /* b_new = a - tr_ti; a_new = a + tr_ti */
    vsubpd %ymm11, %ymm0, %ymm12
    vaddpd %ymm11, %ymm0, %ymm13

    /* Store results */
    vmovupd %ymm12, (%r14)
    vmovupd %ymm13, (%r13)

    /* Advance pointers */
    add $32, %r13                  /* a_ptr += 2 complexes */
    add $32, %r14                  /* b_ptr += 2 complexes */
    add %r15, %rax                 /* tw_ptr += step16 */
    add %r15, %rax                 /* tw_ptr += step16 (j+=2) */

    dec %rdx
    jnz j_loop

j_loop_done:
    /* Next s */
    add %r9, %r12                  /* s += len */
    add %rdi, %r13                 /* a_ptr += len16 */
    add %rdi, %r14                 /* b_ptr += len16 */
    jmp s_loop

s_loop_done:
    shl %r9                        /* len *= 2 */
    jmp stage_loop

/* ------------------------------------------------------------
 * len == 2: scalar SSE complex arithmetic
 * ------------------------------------------------------------ */
handle_len2:
    /* Load first twiddle factor (wr, wi) */
    movsd (%rsi), %xmm0            /* wr */
    movsd 8(%rsi), %xmm1           /* wi */

    xor %r12, %r12                 /* s = 0 */
len2_s_loop:
    cmp %r12, %r8
    jge len2_s_done

    /* a_ptr = y + s*16 */
    mov %r12, %rax
    shl $4, %rax

    /* Load a = (ar, ai) */
    movsd (%rcx, %rax), %xmm2      /* ar */
    movsd 8(%rcx, %rax), %xmm3     /* ai */
    /* Load b = (br, bi) */
    movsd 16(%rcx, %rax), %xmm4    /* br */
    movsd 24(%rcx, %rax), %xmm5    /* bi */

    /* tr = wr*br - wi*bi */
    movapd %xmm0, %xmm6            /* wr */
    movapd %xmm1, %xmm7            /* wi */
    mulsd %xmm4, %xmm6             /* wr*br */
    mulsd %xmm5, %xmm7             /* wi*bi */
    subsd %xmm7, %xmm6             /* tr */

    /* ti = wr*bi + wi*br */
    movapd %xmm0, %xmm7            /* wr */
    movapd %xmm1, %xmm8            /* wi */
    mulsd %xmm5, %xmm7             /* wr*bi */
    mulsd %xmm4, %xmm8             /* wi*br */
    addsd %xmm8, %xmm7             /* ti */

    /* b_new = a - (tr, ti); a_new = a + (tr, ti) */
    movapd %xmm2, %xmm9            /* ar */
    movapd %xmm3, %xmm10           /* ai */
    subsd %xmm6, %xmm9             /* new_br */
    subsd %xmm7, %xmm10            /* new_bi */
    addsd %xmm6, %xmm2             /* new_ar */
    addsd %xmm7, %xmm3             /* new_ai */

    /* Store results */
    movsd %xmm9, 16(%rcx, %rax)
    movsd %xmm10, 24(%rcx, %rax)
    movsd %xmm2, (%rcx, %rax)
    movsd %xmm3, 8(%rcx, %rax)

    add $2, %r12
    jmp len2_s_loop

len2_s_done:
    shl %r9                        /* len *= 2 (now 4) */
    jmp stage_loop

stage_done:
    /* Avoid AVX-SSE transition penalty */
    vzeroupper

    /* Epilogue: restore callee-saved registers */
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret

.size fft, .-fft
