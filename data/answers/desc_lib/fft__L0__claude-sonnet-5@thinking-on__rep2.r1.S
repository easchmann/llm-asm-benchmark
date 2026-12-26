# void fft(long n, const double *tw, const double *x, double *y)
#
# SysV AMD64 calling convention:
#   rdi = n, rsi = tw, rdx = x, rcx = y

    .text
    .globl fft
    .type fft, @function
fft:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rdi, %r12        # r12 = n
    mov  %rsi, %r13        # r13 = tw
    mov  %rdx, %r14        # r14 = x
    mov  %rcx, %r15        # r15 = y

    bsr  %r12, %rbp        # rbp = bits = log2(n)  (n is a power of two)

    # ---------------------------------------------------------------
    # Phase 1: bit-reversal permutation copy x -> y
    # ---------------------------------------------------------------
    xor  %r8, %r8          # r8 = i = 0
.Lbr_loop_i:
    cmp  %r12, %r8
    jge  .Lbr_done

    xor  %r9, %r9          # r9 = r = 0
    xor  %r10, %r10        # r10 = b = 0
.Lbr_loop_b:
    cmp  %rbp, %r10
    jge  .Lbr_done_b

    mov  %r8, %rax         # rax = i
    mov  %r10, %rcx        # cl = b
    shr  %cl, %rax
    and  $1, %rax          # rax = (i >> b) & 1

    mov  %rbp, %rdx        # rdx = bits
    sub  %r10, %rdx        # rdx = bits - b
    dec  %rdx              # rdx = bits - 1 - b
    mov  %rdx, %rcx
    shl  %cl, %rax         # rax = bit << (bits-1-b)
    or   %rax, %r9         # r |= ...

    inc  %r10
    jmp  .Lbr_loop_b
.Lbr_done_b:
    mov  %r9, %rax         # rax = r
    shl  $4, %rax          # rax = 16*r
    add  %r15, %rax        # rax = y + 16*r  (dest)

    mov  %r8, %rdx          # rdx = i
    shl  $4, %rdx           # rdx = 16*i
    add  %r14, %rdx         # rdx = x + 16*i  (src)

    movupd (%rdx), %xmm0
    movupd %xmm0, (%rax)

    inc  %r8
    jmp  .Lbr_loop_i
.Lbr_done:

    # ---------------------------------------------------------------
    # Phase 2: iterative butterfly stages
    # ---------------------------------------------------------------
    mov  $1, %r14          # r14 = lenbits = 1 (len = 2)
    mov  $2, %rbx          # rbx = len = 2
.Louter_len:
    cmp  %r12, %rbx
    jg   .Lfft_done

    mov  %rbx, %r8
    shr  $1, %r8            # r8 = half = len/2

    mov  %r12, %r9
    mov  %r14, %rcx
    shr  %cl, %r9           # r9 = step = n >> lenbits

    xor  %r10, %r10         # r10 = s = 0
.Louter_s:
    cmp  %r12, %r10
    jge  .Lnext_len

    xor  %r11, %r11         # r11 = j = 0
.Linner_j:
    cmp  %r8, %r11
    jge  .Lnext_s

    mov  %r11, %rax
    imul %r9, %rax          # rax = j*step
    shl  $4, %rax           # rax = 16*j*step
    add  %r13, %rax         # rax = tw address
    mov  %rax, %rdx
    movsd (%rdx), %xmm0     # wr
    movsd 8(%rdx), %xmm1    # wi

    lea  (%r10, %r11, 1), %rax   # rax = s+j
    mov  %rax, %rdx
    shl  $4, %rdx
    add  %r15, %rdx               # rdx = &y[2*(s+j)]  (a)
    add  %r8, %rax                # rax = s+j+half
    shl  $4, %rax
    add  %r15, %rax
    mov  %rax, %rcx               # rcx = &y[2*(s+j+half)] (b)

    movsd (%rcx), %xmm2     # b0
    movsd 8(%rcx), %xmm3    # b1

    movsd %xmm0, %xmm4
    mulsd %xmm2, %xmm4      # wr*b0
    movsd %xmm1, %xmm5
    mulsd %xmm3, %xmm5      # wi*b1
    subsd %xmm5, %xmm4      # tr = wr*b0 - wi*b1

    movsd %xmm0, %xmm6
    mulsd %xmm3, %xmm6      # wr*b1
    movsd %xmm1, %xmm7
    mulsd %xmm2, %xmm7      # wi*b0
    addsd %xmm7, %xmm6      # ti = wr*b1 + wi*b0

    movsd (%rdx), %xmm8     # a0
    movsd 8(%rdx), %xmm9    # a1

    movsd %xmm8, %xmm10
    subsd %xmm4, %xmm10     # a0 - tr
    movsd %xmm9, %xmm11
    subsd %xmm6, %xmm11     # a1 - ti
    movsd %xmm10, (%rcx)
    movsd %xmm11, 8(%rcx)

    addsd %xmm4, %xmm8      # a0 + tr
    addsd %xmm6, %xmm9      # a1 + ti
    movsd %xmm8, (%rdx)
    movsd %xmm9, 8(%rdx)

    inc  %r11
    jmp  .Linner_j
.Lnext_s:
    add  %rbx, %r10
    jmp  .Louter_s
.Lnext_len:
    shl  $1, %rbx
    inc  %r14
    jmp  .Louter_len
.Lfft_done:

    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret
    .size fft, .-fft
