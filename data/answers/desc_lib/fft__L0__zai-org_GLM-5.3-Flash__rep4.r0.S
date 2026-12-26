# fft(long n, const double *tw, const double *x, double *y)
# System V AMD64: n in %rdi, tw in %rsi, x in %rdx, y in %rcx
# 128-bit AVX + SSE2. No calls, no AVX-512.

    .text
    .globl  fft
    .type   fft, @function
    .align  16
fft:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # callee-saved copies of the arguments
    # %r12 = n, %r13 = tw, %r14 = x (phase 1) / scratch (phase 2), %r15 = y
    mov     %rdi, %r12
    mov     %rsi, %r13
    mov     %rdx, %r14
    mov     %rcx, %r15

    # %xmm15 = {-0.0, +0.0} : constant used to negate only one lane
    vmovapd .Lsignflip(%rip), %xmm15

    # ---------------- bits = log2(n) ----------------
    # bits = 0; while ((1 << bits) < n) bits++
    mov     $1, %eax                # %rax = 1 << bits
    xor     %ebx, %ebx              # %rbx = bits
.Lbits:
    cmp     %r12, %rax
    jae     .Lbits_end
    inc     %rbx
    add     %rax, %rax
    jmp     .Lbits
.Lbits_end:

    # ---------------- bit-reversal permutation ----------------
    # for i in 0..n-1: r = bit-reverse(i) over 'bits' bits; copy 16 bytes
    xor     %r10d, %r10d            # %r10 = i
.Lbr:
    cmp     %r12, %r10
    jae     .Lbr_end
    xor     %eax, %eax              # %rax = r
    mov     %r10, %r11              # %r11 = shifting copy of i
    mov     %rbx, %rcx              # loop over 'bits' bits
.Lbr_bits:
    add     %eax, %eax              # r <<= 1
    bt      $0, %r11d
    adc     $0, %eax                # r |= (i & 1)
    shr     %r11                    # i >>= 1
    dec     %rcx
    jnz     .Lbr_bits
    # copy x[2i..2i+1] -> y[2r..2r+1]  (byte offsets i*16, r*16)
    mov     %r10, %rsi
    shl     $4, %rsi
    mov     %rax, %rdx
    shl     $4, %rdx
    movdqu  (%r14,%rsi), %xmm0
    movdqu  %xmm0, (%r15,%rdx)
    inc     %r10
    jmp     .Lbr
.Lbr_end:

    # ---------------- butterflies ----------------
    # len = 2,4,...,n ; step = n/len ; half = len/2
    # twiddle for (len, j) is complex element j*step of tw (byte offset 16*j*step)
    mov     $2, %r9                 # %r9  = len
.Lstage:
    cmp     %r12, %r9
    ja      .Ldone

    mov     %r12, %rax
    xor     %edx, %edx
    div     %r9                     # %rax = step = n / len
    mov     %rax, %r8               # %r8  = number of blocks (n/len)
    shl     $4, %rax
    mov     %rax, %r11              # %r11 = 16*step : twiddle byte advance per j

    mov     %r9, %r10
    shr     $1, %r10                # %r10 = half
    mov     %r10, %rax
    shl     $4, %rax
    mov     %rax, %rbx              # %rbx = 16*half : byte distance b - a
    add     %rax, %rax              # %rax = 16*len  : s byte advance per block

    xor     %ecx, %ecx              # %rcx = s, in bytes (s*16)
.Ls:
    lea     (%r15,%rcx), %rsi       # %rsi = pa = &y[2*(s + j)]
    mov     %rsi, %rdi
    add     %rbx, %rdi              # %rdi = pb = &y[2*(s + j + half)]
    mov     %r13, %r14              # %r14 = twiddle pointer
    mov     %r10, %rdx              # %rdx = j (runs over 'half' values)
.Lj:
    vmovddup (%r14), %xmm0          # {wr, wr}
    vmovddup 8(%r14), %xmm5         # {wi, wi}
    vmovupd (%rdi), %xmm2           # (b0, b1)
    vpermilpd $1, %xmm2, %xmm3      # (b1, b0)
    vmulpd  %xmm2, %xmm0, %xmm4     # (wr*b0, wr*b1)
    vmulpd  %xmm3, %xmm5, %xmm6     # (wi*b1, wi*b0)
    vxorpd  %xmm15, %xmm6, %xmm6    # (-wi*b1, +wi*b0)
    vaddpd  %xmm6, %xmm4, %xmm7     # (tr, ti) = (wr*b0-wi*b1, wr*b1+wi*b0)

    vmovupd (%rsi), %xmm1           # (a0, a1)
    vaddpd  %xmm7, %xmm1, %xmm8     # a + t
    vsubpd  %xmm7, %xmm1, %xmm9     # a - t
    vmovupd %xmm8, (%rsi)           # a = a + t
    vmovupd %xmm9, (%rdi)           # b = a_old - t

    add     $16, %rsi
    add     $16, %rdi
    add     %r11, %r14              # next twiddle
    dec     %rdx
    jnz     .Lj

    add     %rax, %rcx              # s += len (in bytes)
    dec     %r8
    jnz     .Ls

    add     %r9, %r9                # len *= 2
    jmp     .Lstage

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %rbx
    pop     %rbp
    ret
.Lend_fft:
    .size   fft, .Lend_fft-fft

    .section .rodata
    .align  16
.Lsignflip:
    # {-0.0, +0.0} as raw IEEE-754 bit patterns
    .long   0
    .long   -2147483648             # high dword of -0.0 (sign bit set)
    .long   0
    .long   0
