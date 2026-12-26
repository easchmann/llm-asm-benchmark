.text
.globl fft
.type fft, @function
fft:
    push %rbx
    push %r12
    push %r13
    push %r14
    push %r15

    // rdi = n, rsi = tw, rdx = x, rcx = y

    // --- compute bits = ceil(log2(n)) such that (1<<bits) >= n ---
    xorq %r9, %r9          // bits = 0
    movq $1, %rax          // 1L << bits
.Lbits_loop:
    cmpq %rdi, %rax
    jge .Lbits_done
    addq %rax, %rax
    incq %r9
    jmp .Lbits_loop
.Lbits_done:
    // r9 = bits

    // --- bit-reversal permutation copy: y[2*r] = x[2*i], etc. ---
    xorq %r10, %r10        // i = 0
.Lperm_loop:
    cmpq %rdi, %r10
    jge .Lperm_done

    movq %r10, %rax         // t = i
    xorq %r11, %r11         // r = 0
    xorq %r8, %r8           // b = 0
.Lrev_loop:
    cmpq %r9, %r8
    jge .Lrev_done
    movq %rax, %rbx
    andq $1, %rbx            // bit = t & 1
    shlq $1, %r11             // r <<= 1
    orq %rbx, %r11            // r |= bit
    shrq $1, %rax             // t >>= 1
    incq %r8
    jmp .Lrev_loop
.Lrev_done:
    leaq (%r10,%r10), %r12    // 2*i
    leaq (%r11,%r11), %r13    // 2*r
    movsd (%rdx,%r12,8), %xmm0
    movsd 8(%rdx,%r12,8), %xmm1
    movsd %xmm0, (%rcx,%r13,8)
    movsd %xmm1, 8(%rcx,%r13,8)

    incq %r10
    jmp .Lperm_loop
.Lperm_done:

    cmpq $2, %rdi
    jl .Lfft_done

    // --- iterative FFT stages ---
    movq $2, %r14            // len = 2
.Llen_loop:
    cmpq %rdi, %r14
    jg .Llen_done

    movq %r14, %r15          // half = len
    shrq $1, %r15            // half = len / 2

    movq %rdi, %rax          // step = n / len
    xorq %rdx, %rdx
    divq %r14
    movq %rax, %rbx          // step

    xorq %r12, %r12          // s = 0
.Ls_loop:
    cmpq %rdi, %r12
    jge .Ls_done

    xorq %r13, %r13          // j = 0
.Lj_loop:
    cmpq %r15, %r13
    jge .Lj_done

    // twiddle index = 2*j*step
    movq %r13, %rax
    imulq %rbx, %rax
    leaq (%rax,%rax), %r8
    movsd (%rsi,%r8,8), %xmm0    // wr
    movsd 8(%rsi,%r8,8), %xmm1   // wi

    // idx_a = 2*(s+j)
    movq %r12, %r9
    addq %r13, %r9
    leaq (%r9,%r9), %r9
    leaq (%rcx,%r9,8), %r10      // a pointer

    // idx_b = idx_a + 2*half
    leaq (%r9,%r15,2), %r11
    leaq (%rcx,%r11,8), %r11     // b pointer

    movsd (%r10), %xmm2          // a0
    movsd 8(%r10), %xmm3         // a1
    movsd (%r11), %xmm4          // b0
    movsd 8(%r11), %xmm5         // b1

    // tr = wr*b0 - wi*b1
    movapd %xmm0, %xmm6
    mulsd %xmm4, %xmm6           // wr*b0
    movapd %xmm1, %xmm7
    mulsd %xmm5, %xmm7           // wi*b1
    subsd %xmm7, %xmm6           // tr

    // ti = wr*b1 + wi*b0
    mulsd %xmm5, %xmm0           // wr*b1
    mulsd %xmm4, %xmm1           // wi*b0
    addsd %xmm1, %xmm0           // ti

    // b_new = a - t
    movapd %xmm2, %xmm4
    subsd %xmm6, %xmm4
    movapd %xmm3, %xmm5
    subsd %xmm0, %xmm5
    movsd %xmm4, (%r11)
    movsd %xmm5, 8(%r11)

    // a_new = a + t
    addsd %xmm6, %xmm2
    addsd %xmm0, %xmm3
    movsd %xmm2, (%r10)
    movsd %xmm3, 8(%r10)

    incq %r13
    jmp .Lj_loop
.Lj_done:
    addq %r14, %r12
    jmp .Ls_loop
.Ls_done:
    addq %r14, %r14
    jmp .Llen_loop
.Llen_done:
.Lfft_done:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbx
    ret
.size fft, .-fft
