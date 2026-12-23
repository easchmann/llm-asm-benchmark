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
    xorq    %rax, %rax        // i = 0 (complex index)
    xorq    %rbx, %rbx        // r = 0 (complex index)
    movq    %r15, %r12        // m = n
    shrq    $1, %r12          // m = n/2

.Lbitrev_loop:
    cmpq    %r15, %rax
    jge     .Lbitrev_done

    // Byte offsets: i*16, r*16
    movq    %rax, %r13
    shlq    $4, %r13          // i*16
    movq    %rbx, %r11
    shlq    $4, %r11          // r*16

    // Load complex from x[i] and store to y[r]
    vmovupd (%rdx, %r13, 1), %xmm0
    vmovupd %xmm0, (%rcx, %r11, 1)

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
    movq    $2, %r8           // len (complex count)
    movq    %r15, %r10        // step = n
    shrq    $1, %r10          // step = n/2

.Llen_loop:
    cmpq    %r15, %r8
    jg      .Lfft_done

    // half = len/2
    movq    %r8, %r9
    shrq    $1, %r9           // half (complex count)

    // s = 0 (complex index)
    xorq    %r11, %r11

.Ls_loop:
    cmpq    %r15, %r11
    jge     .Ls_loop_done

    // s16 = s * 16 (byte offset)
    movq    %r11, %r13
    shlq    $4, %r13          // s16
    // half16 = half * 16 (byte offset)
    movq    %r9, %r12
    shlq    $4, %r12          // half16
    // step16 = step * 16 (byte offset)
    movq    %r10, %rax
    shlq    $4, %rax          // step16

    // j = 0 (complex index)
    xorq    %rdx, %rdx

.Lj_loop:
    cmpq    %r9, %rdx
    jge     .Lj_loop_done

    // j16 = j * 16 (byte offset)
    movq    %rdx, %rbx
    shlq    $4, %rbx          // j16

    // a_ptr = y + s16 + j16
    leaq    (%rcx, %r13, 1), %rsi
    addq    %rbx, %rsi
    // b_ptr = y + s16 + half16 + j16
    leaq    (%rcx, %r13, 1), %rdi
    addq    %r12, %rdi
    addq    %rbx, %rdi
    // tw_ptr = tw + j * step16
    movq    %rdx, %rbx
    imulq   %rax, %rbx
    addq    %r14, %rbx

    // Load w, b, a
    vmovupd (%rbx), %xmm0     // w = (wr, wi)
    vmovupd (%rdi), %xmm1     // b = (br, bi)
    vmovupd (%rsi), %xmm2     // a = (ar, ai)

    // Complex multiplication: t = w * b
    // xmm0 = (wr, wi)
    // xmm1 = (br, bi)
    
    // Compute wr*br and wi*bi
    vmulpd  %xmm1, %xmm0, %xmm3   // xmm3 = (wr*br, wi*bi)
    // Swap b to get (bi, br)
    vshufpd $1, %xmm1, %xmm1, %xmm1  // xmm1 = (bi, br)
    // Compute wr*bi and wi*br
    vmulpd  %xmm1, %xmm0, %xmm4   // xmm4 = (wr*bi, wi*br)

    // tr = wr*br - wi*bi
    vmovapd %xmm3, %xmm5          // xmm5 = (wr*br, wi*bi)
    vshufpd $1, %xmm3, %xmm3, %xmm3  // xmm3 = (wi*bi, wr*br)
    vsubpd  %xmm3, %xmm5, %xmm5   // xmm5 = (wr*br - wi*bi, wi*bi - wr*br) -> low = tr

    // ti = wr*bi + wi*br
    vmovapd %xmm4, %xmm6          // xmm6 = (wr*bi, wi*br)
    vshufpd $1, %xmm4, %xmm4, %xmm4  // xmm4 = (wi*br, wr*bi)
    vaddpd  %xmm4, %xmm6, %xmm6   // xmm6 = (wr*bi+wi*br, wr*bi+wi*br) -> both = ti

    // Form t = (tr, ti) in xmm5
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
    addq    %r8, %r11         // s += len (complex count)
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
