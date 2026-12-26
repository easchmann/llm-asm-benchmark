# fft.S
# void fft(long n, const double *tw, const double *x, double *y)
#
# SysV x86-64 calling convention:
#   rdi = n
#   rsi = tw
#   rdx = x
#   rcx = y
#
# Iterative radix-2 Cooley-Tukey DIT FFT:
#   1) copy x into y applying a bit-reversal permutation (over log2(n) bits)
#   2) perform log2(n) butterfly stages in place on y, using the supplied
#      twiddle table tw (tw[m] = e^{-2*pi*i*m/n}, m = 0 .. n/2-1)

    .text
    .globl fft
    .type fft, @function
fft:
    cmp     $1, %rdi
    jne     .Lgeneral

    # n == 1 : trivial copy
    movsd   (%rdx), %xmm0
    movsd   8(%rdx), %xmm1
    movsd   %xmm0, (%rcx)
    movsd   %xmm1, 8(%rcx)
    ret

.Lgeneral:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rcx, %r8        # r8 = y (kept constant through the function)

    bsr     %rdi, %r9        # r9 = L = log2(n)  (n is a power of two >= 2)

    #-----------------------------------------------------------
    # Phase 1: bit-reversal permutation copy  y[bitrev(j)] = x[j]
    #-----------------------------------------------------------
    xor     %r11, %r11       # j = 0

.Lperm_loop:
    cmp     %rdi, %r11
    jae     .Lperm_done

    mov     %r11, %rax       # t = j
    xor     %rcx, %rcx       # rev = 0
    mov     %r9, %r10        # inner counter = L

.Lrev_loop:
    test    %r10, %r10
    jz      .Lrev_done
    shl     $1, %rcx         # rev <<= 1
    mov     %rax, %r13
    and     $1, %r13         # r13 = t & 1
    or      %r13, %rcx       # rev |= (t & 1)
    shr     $1, %rax         # t >>= 1
    dec     %r10
    jmp     .Lrev_loop
.Lrev_done:
    # rcx = bit-reversal of j over L bits

    mov     %r11, %r14
    shl     $4, %r14         # r14 = 16*j
    lea     (%rdx,%r14), %r13   # r13 = x + 16*j  (source address)

    mov     %rcx, %r15
    shl     $4, %r15         # r15 = 16*rev
    lea     (%r8,%r15), %r14    # r14 = y + 16*rev (destination address)

    movsd   (%r13), %xmm0
    movsd   8(%r13), %xmm1
    movsd   %xmm0, (%r14)
    movsd   %xmm1, 8(%r14)

    inc     %r11
    jmp     .Lperm_loop
.Lperm_done:

    #-----------------------------------------------------------
    # Phase 2: butterfly stages, in place on y
    #-----------------------------------------------------------
    mov     %rdi, %rax
    shl     $1, %rax
    lea     (%r8,%rax,8), %rdx   # rdx = y_end = y + 16*n

    mov     $1, %r10             # half = 1
    mov     %rdi, %r11
    shr     $1, %r11             # wstep = n/2

.Lstage_loop:
    cmp     %rdi, %r10
    jae     .Lstage_done         # while half < n

    mov     %r10, %r9
    shl     $5, %r9               # r9  = 16*len = 32*half  (pbase increment)

    mov     %r10, %rbx
    shl     $4, %rbx              # rbx = 16*half

    mov     %r11, %r15
    shl     $4, %r15              # r15 = 16*wstep (twiddle pointer increment)

    mov     %r8, %rax             # pbase = y

.Lblock_loop:
    cmp     %rdx, %rax
    jae     .Lblock_done          # while pbase < y_end

    mov     %rax, %rcx            # py1 = pbase
    lea     (%rax,%rbx), %r12     # py2 = pbase + 16*half
    lea     (%rax,%rbx), %r14     # py1_end = pbase + 16*half
    mov     %rsi, %r13            # pt = tw

.Lk_loop:
    cmp     %r14, %rcx
    jae     .Lk_done              # while py1 < py1_end

    movsd   (%r13), %xmm0         # wre
    movsd   8(%r13), %xmm1        # wim
    movsd   (%rcx), %xmm2         # are
    movsd   8(%rcx), %xmm3        # aim
    movsd   (%r12), %xmm4         # bre
    movsd   8(%r12), %xmm5        # bim

    movsd   %xmm0, %xmm6
    mulsd   %xmm4, %xmm6          # xmm6 = wre*bre
    movsd   %xmm1, %xmm7
    mulsd   %xmm5, %xmm7          # xmm7 = wim*bim
    subsd   %xmm7, %xmm6          # xmm6 = tre = wre*bre - wim*bim

    mulsd   %xmm5, %xmm0          # xmm0 = wre*bim
    mulsd   %xmm4, %xmm1          # xmm1 = wim*bre
    addsd   %xmm1, %xmm0          # xmm0 = tim = wre*bim + wim*bre

    movsd   %xmm2, %xmm4          # xmm4 = are (copy)
    addsd   %xmm6, %xmm2          # xmm2 = are + tre
    subsd   %xmm6, %xmm4          # xmm4 = are - tre

    movsd   %xmm3, %xmm5          # xmm5 = aim (copy)
    addsd   %xmm0, %xmm3          # xmm3 = aim + tim
    subsd   %xmm0, %xmm5          # xmm5 = aim - tim

    movsd   %xmm2, (%rcx)
    movsd   %xmm3, 8(%rcx)
    movsd   %xmm4, (%r12)
    movsd   %xmm5, 8(%r12)

    add     $16, %rcx
    add     $16, %r12
    add     %r15, %r13
    jmp     .Lk_loop
.Lk_done:

    add     %r9, %rax              # pbase += 16*len
    jmp     .Lblock_loop
.Lblock_done:

    shl     $1, %r10               # half *= 2
    shr     $1, %r11               # wstep /= 2
    jmp     .Lstage_loop
.Lstage_done:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size fft, .-fft
