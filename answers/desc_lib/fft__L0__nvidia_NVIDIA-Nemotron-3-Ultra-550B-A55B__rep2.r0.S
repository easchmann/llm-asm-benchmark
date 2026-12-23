.text
.globl fft
.type fft, @function
fft:
    // Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    // Arguments:
    // rdi = n, rsi = tw, rdx = x, rcx = y
    movq    %rdi, %r15        // n
    movq    %rsi, %r14        // tw
    // rdx = x, rcx = y (already in place)

    // ---------- Bit-reversal permutation ----------
    // r = 0
    xorq    %rax, %rax        // i = 0
    xorq    %rbx, %rbx        // r = 0
    movq    %r15, %r12        // m = n
    shrq    $1, %r12          // m = n/2

.Lbitrev_loop:
    cmpq    %r15, %rax
    jge     .Lbitrev_done

    // Load complex from x[i] and store to y[r]
    vmovupd (%rdx, %rax, 16), %xmm0
    vmovupd %xmm0, (%rcx, %rbx, 16)

    // Update r for next i
    movq    %r12, %r13        // m = n/2
    testq   %rbx, %r13
    jz      .Lbitrev_xor
.Lbitrev_while:
    xorq    %r13, %rbx
    shrq    %r13
    testq   %rbx, %r13
    jnz     .Lbitrev_while
.Lbitrev_xor:
    xorq    %r13, %rbx

    incq    %rax
    jmp     .Lbitrev_loop

.Lbitrev_done:

    // ---------- FFT butterflies ----------
    // len = 2, step = n/2
    movq    $2, %r8           // len
    movq    %r15, %r10        // step = n
    shrq    $1, %r10          // step = n/2

.Llen_loop:
    cmpq    %r15, %r8
    jg      .Lfft_done

    // half = len/2
    movq    %r8, %r9
    shrq    $1, %r9           // half

    // s = 0
    xorq    %r11, %r11

.Ls_loop:
    cmpq    %r15, %r11
    jge     .Ls_loop_done

    // Precompute s16 = s*16, half16 = half*16, step16 = step*16
    movq    %r11, %r13
    shlq    $4, %r13          // s16
    movq    %r9, %r12
    shlq    $4, %r12          // half16
    movq    %r10, %rax
    shlq    $4, %rax          // step16

    // j = 0
    xorq    %rdx, %rdx

.Lj_loop:
    cmpq    %r9, %rdx
    jge     .Lj_loop_done

    // a_ptr = y + s16 + j*16
    leaq    (%rcx, %rdx, 16), %rsi
    addq    %r13, %rsi
    // b_ptr = y + s16 + half16 + j*16
    leaq    (%rcx, %rdx, 16), %rdi
    addq    %r13, %rdi
    addq    %r12, %rdi
    // tw_ptr = tw + j*step16
    movq    %rdx, %rbx
    imulq   %rax, %rbx
    addq    %r14, %rbx

    // Load w, b, a
    vmovupd (%rbx), %xmm0     // w = (wr, wi)
    vmovupd (%rdi), %xmm1     // b = (br, bi)
    vmovupd (%rsi), %xmm2     // a = (ar, ai)

    // Complex multiplication: t = w * b
    vmulpd  %xmm1, %xmm0, %xmm3   // xmm3 = w * b = (wr*br, wi*bi)
    vshufpd $1, %xmm1, %xmm1, %xmm1  // xmm1 = (bi, br)
    vmulpd  %xmm1, %xmm0, %xmm4   // xmm4 = w * b_swap = (wr*bi, wi*br)

    // tr = wr*br - wi*bi
    vshufpd $1, %xmm3, %xmm3, %xmm3  // xmm3 = (wi*bi, wr*br)
    vsubpd  %xmm3, %xmm5, %xmm5   // xmm5 = xmm5 - xmm3? Wait, need to set xmm5 first.
    // Actually, we need to copy xmm3 to xmm5 before shuffling.
    // Let's redo this section with correct register usage:
    // We'll use xmm5 for tr, xmm6 for ti.
    vmovapd %xmm3, %xmm5          // xmm5 = (wr*br, wi*bi)
    vshufpd $1, %xmm3, %xmm3, %xmm3  // xmm3 = (wi*bi, wr*br)
    vsubpd  %xmm3, %xmm5, %xmm5   // xmm5 = (wr*br - wi*bi, wi*bi - wr*br) -> low = tr

    // ti = wr*bi + wi*br
    vmovapd %xmm4, %xmm6          // xmm6 = (wr*bi, wi*br)
    vshufpd $1, %xmm4, %xmm4, %xmm4  // xmm4 = (wi*br, wr*bi)
    vaddpd  %xmm4, %xmm6, %xmm6   // xmm6 = (wr*bi+wi*br, wr*bi+wi*br) -> both = ti

    // Form t = (tr, ti)
    vshufpd $0, %xmm5, %xmm5, %xmm5  // xmm5 = (tr, tr)
    vunpcklpd %xmm6, %xmm5, %xmm5    // xmm5 = (tr, ti)

    // a + t, a - t
    vaddpd  %xmm5, %xmm2, %xmm7
    vsubpd  %xmm5, %xmm2, %xmm8

    // Store results
    vmovupd %xmm7, (%rsi)
    vmovupd %xmm8, (%rdi)

    incq    %rdx
    jmp     .Lj_loop

.Lj_loop_done:
    addq    %r8, %r11         // s += len
    jmp     .Ls_loop

.Ls_loop_done:
    shlq    $1, %r8           // len *= 2
    shrq    $1, %r10          // step /= 2
    jmp     .Llen_loop

.Lfft_done:
    // Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size fft, .-fft
