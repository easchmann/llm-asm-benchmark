.section .text
.global fft
.type fft, @function

fft:
    /* Prologue: save callee-saved registers */
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Arguments (System V AMD64 ABI):
       rdi = n
       rsi = tw
       rdx = x
       rcx = y
    */
    mov     %rdi, %r14        /* r14 = n (constant) */
    mov     %rsi, %r13        /* r13 = tw base */
    mov     %rcx, %r12        /* r12 = y base */
    /* rdx = x base, used directly in bit-reversal */

    /* Compute bits = log2(n) */
    mov     %r14, %rax
    bsr     %rax, %r15        /* r15 = bits */

    /* Bit-reversal permutation */
    xor     %rbx, %rbx        /* rbx = i = 0 */
.br_loop:
    mov     %rbx, %rax        /* copy i */
    xor     %r11, %r11        /* r11 = r = 0 */
    mov     %r15, %rcx        /* rcx = bits */
    test    %rcx, %rcx
    jz      .br_copy
.br_inner:
    shl     %r11
    shr     %rax
    adc     $0, %r11
    dec     %rcx
    jnz     .br_inner
.br_copy:
    vmovsd  (%rdx,%rbx,16), %xmm0      /* x[2*i]   */
    vmovsd  8(%rdx,%rbx,16), %xmm1     /* x[2*i+1] */
    vmovsd  %xmm0, (%r12,%r11,16)      /* y[2*r]   */
    vmovsd  %xmm1, 8(%r12,%r11,16)     /* y[2*r+1] */
    inc     %rbx
    cmp     %rbx, %r14
    jne     .br_loop

    /* FFT stages */
    mov     $2, %r10                /* r10 = len */
.stage_loop:
    mov     %r10, %r11
    shr     %r11                    /* r11 = half = len/2 */

    mov     %r14, %rax              /* n */
    xor     %rdx, %rdx
    div     %r10                    /* rax = step_complex = n/len */
    mov     %rax, %r8               /* r8 = step_complex */
    lea     (%r8,%r8,1), %rax       /* 2*step_complex */
    shl     $3, %rax                /* *8 -> bytes per complex? Actually 2*step_complex doubles *8 = 16*step_complex bytes */
    mov     %rax, %r9               /* r9 = step2_8 = 16 * step_complex */

    xor     %rbx, %rbx              /* rbx = s = 0 */
.s_loop:
    lea     (%r12,%rbx,16), %rcx    /* rcx = a_ptr = y + 16*s */
    lea     (%rcx,%r10,8), %rdx     /* rdx = b_ptr = a_ptr + len*8 */
    mov     %r13, %rsi              /* rsi = tw_ptr = tw base */
    xor     %rax, %rax              /* rax = j = 0 */
.j_loop:
    vmovsd  (%rsi), %xmm0           /* wr */
    vmovsd  8(%rsi), %xmm1          /* wi */
    vmovsd  (%rcx), %xmm2           /* a_real */
    vmovsd  8(%rcx), %xmm3          /* a_imag */
    vmovsd  (%rdx), %xmm4           /* b_real */
    vmovsd  8(%rdx), %xmm5          /* b_imag */

    vmulsd  %xmm4, %xmm0, %xmm6     /* wr * b_real */
    vmulsd  %xmm5, %xmm1, %xmm7     /* wi * b_imag */
    vsubsd  %xmm7, %xmm6, %xmm6     /* tr = wr*b_real - wi*b_imag */

    vmulsd  %xmm5, %xmm0, %xmm7     /* wr * b_imag */
    vmulsd  %xmm4, %xmm1, %xmm8     /* wi * b_real */
    vaddsd  %xmm8, %xmm7, %xmm7     /* ti = wr*b_imag + wi*b_real */

    vsubsd  %xmm6, %xmm2, %xmm4     /* b_real = a_real - tr */
    vsubsd  %xmm7, %xmm3, %xmm5     /* b_imag = a_imag - ti */
    vaddsd  %xmm6, %xmm2, %xmm2     /* a_real = a_real + tr */
    vaddsd  %xmm7, %xmm3, %xmm3     /* a_imag = a_imag + ti */

    vmovsd  %xmm4, (%rdx)           /* store b_real */
    vmovsd  %xmm5, 8(%rdx)          /* store b_imag */
    vmovsd  %xmm2, (%rcx)           /* store a_real */
    vmovsd  %xmm3, 8(%rcx)          /* store a_imag */

    add     $16, %rcx               /* a_ptr += 16 */
    add     $16, %rdx               /* b_ptr += 16 */
    add     %r9, %rsi               /* tw_ptr += step2_8 */
    inc     %rax
    cmp     %rax, %r11
    jne     .j_loop

    add     %r10, %rbx              /* s += len */
    cmp     %rbx, %r14
    jne     .s_loop

    shl     %r10                    /* len *= 2 */
    cmp     %r10, %r14
    jne     .stage_loop

    /* Epilogue: restore callee-saved registers */
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size fft, .-fft
