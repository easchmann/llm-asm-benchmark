    .text
    .globl fft
    .type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y
# Iterative radix-2 decimation-in-time FFT.
# Complex numbers are stored as two consecutive doubles (real, imag).

fft:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = tw
    mov     %rdx, %r14          # r14 = x
    mov     %rcx, %r15          # r15 = y

    # rbx = log2(n)  (n >= 1, so bsr is defined)
    bsr     %r12, %rbx

    # ---------------------------------------------------------------
    # Bit-reversal copy: y[rev(j)] = x[j], j = 0 .. n-1
    # ---------------------------------------------------------------
    xor     %r8d, %r8d          # r8 = j
.Lcopy:
    mov     %r8, %rax
    xor     %r9d, %r9d          # r9 = reversed bits of j
    mov     %ebx, %ecx
    test    %ecx, %ecx
    jz      .Lrevdone
.Lrev:
    shr     $1, %rax            # shift out next bit into CF
    adc     %r9, %r9            # r9 = 2*r9 + CF
    dec     %ecx
    jnz     .Lrev
.Lrevdone:
    mov     %r8, %rdx
    shl     $4, %rdx            # 16 bytes per complex element
    vmovupd (%r14,%rdx), %xmm0  # x[j]
    mov     %r9, %rdx
    shl     $4, %rdx
    vmovupd %xmm0, (%r15,%rdx)  # y[rev(j)] = x[j]
    inc     %r8
    cmp     %r12, %r8
    jb      .Lcopy

    # n == 1: nothing more to do (tw has no elements either)
    cmp     $2, %r12
    jb      .Ldone

    # ---------------------------------------------------------------
    # Butterfly stages: len = 2, 4, ..., n
    #   half = len/2, twiddle stride = n/len complex elems
    # ---------------------------------------------------------------
    mov     $2, %r8             # r8 = len
    mov     %r12, %r10
    shl     $3, %r10            # r10 = twiddle stride in bytes = 16*(n/2)
.Lstage:
    mov     %r8, %r9
    shr     $1, %r9             # r9 = half = len/2
    xor     %r11d, %r11d        # r11 = block base b (complex index)
.Lblock:
    mov     %r11, %rax
    shl     $4, %rax
    lea     (%r15,%rax), %rbx   # rbx = &y[b]
    mov     %r9, %rax
    shl     $4, %rax
    lea     (%rbx,%rax), %rbp   # rbp = &y[b+half]
    mov     %r13, %rdx          # rdx = twiddle pointer (tw[0])
    mov     %r9, %rcx           # j = half iterations
.Linner:
    # t = y[b+j+half] * w,  w = tw[j*step] = [c,d]
    vmovupd (%rbp), %xmm1       # [a, b]
    vmovupd (%rdx), %xmm2       # [c, d]
    vmovddup %xmm1, %xmm3       # [a, a]
    vunpckhpd %xmm1, %xmm1, %xmm4   # [b, b]
    vpermilpd $1, %xmm2, %xmm5  # [d, c]
    vmulpd  %xmm2, %xmm3, %xmm3 # [a*c, a*d]
    vmulpd  %xmm5, %xmm4, %xmm4 # [b*d, b*c]
    vaddsubpd %xmm4, %xmm3, %xmm6   # t = [a*c-b*d, a*d+b*c]
    vmovupd (%rbx), %xmm0       # u = y[b+j]
    vaddpd  %xmm6, %xmm0, %xmm7
    vsubpd  %xmm6, %xmm0, %xmm1
    vmovupd %xmm7, (%rbx)       # y[b+j]      = u + t
    vmovupd %xmm1, (%rbp)       # y[b+j+half] = u - t
    add     $16, %rbx
    add     $16, %rbp
    add     %r10, %rdx          # next twiddle factor
    dec     %rcx
    jnz     .Linner
    add     %r8, %r11           # b += len
    cmp     %r12, %r11
    jb      .Lblock
    add     %r8, %r8            # len *= 2
    shr     $1, %r10            # twiddle stride /= 2
    cmp     %r12, %r8
    jbe     .Lstage

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
