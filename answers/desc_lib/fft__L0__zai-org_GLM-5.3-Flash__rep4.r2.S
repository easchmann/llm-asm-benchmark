# fft(long n, const double *tw, const double *x, double *y)
# System V AMD64: n in %rdi, tw in %rsi, x in %rdx, y in %rcx
# AVX (256-bit) with scalar (SSE-width) tail. No calls, no AVX-512.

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
    # %r12 = n, %r13 = tw, %r14 = x (phase 1) / tw ptr (phase 2), %r15 = y
    mov     %rdi, %r12
    mov     %rsi, %r13
    mov     %rdx, %r14
    mov     %rcx, %r15

    # %ymm7 (and its low half %xmm7) = {-0.0, +0.0} constant:
    # xor with it negates the low lane of any pair, keeps the high lane.
    vmovupd .Lsignflip(%rip), %ymm7

    # ---------------- bits = log2(n) ----------------
    # bits = 0; while ((1 << bits) < n) bits++
    mov     $1, %rax                # %rax = 1 << bits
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
    mov     %rbx, %rcx              # %rcx = bits (may be 0 when n == 1)
    jrcxz   .Lbr_store              # bits == 0 -> r stays 0, just copy
.Lbr_bits:
    add     %rax, %rax              # r <<= 1
    bt      $0, %r11
    adc     $0, %rax                # r |= (i & 1)
    shr     %r11                    # i >>= 1
    dec     %rcx
    jnz     .Lbr_bits
.Lbr_store:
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
    # len = 2,4,...,n ; step = n/len ; half = len/2 ; blocks = n/len
    # twiddle for (len, j) is tw[j*step] (byte offset 16*j*step)
    mov     $2, %r9                 # %r9  = len
.Lstage:
    cmp     %r12, %r9
    ja      .Ldone

    mov     %r12, %rax
    xor     %edx, %edx
    div     %r9                     # %rax = step = n / len
    mov     %rax, %r8               # %r8  = number of blocks (n / len)
    shl     $4, %rax
    mov     %rax, %r11              # %r11 = 16*step : twiddle byte stride per j

    mov     %r9, %r10
    shr     $1, %r10                # %r10 = half
    mov     %r10, %rax
    shl     $4, %rax
    mov     %rax, %rbx              # %rbx = 16*half : byte distance b - a
    add     %rax, %rax              # %rax = 16*len  : s byte advance per block

    xor     %ecx, %ecx              # %rcx = s, in bytes (s*16)
.Ls:
    lea     (%r15,%rcx), %rsi       # %rsi = &y[2*(s + j)]      (a)
    mov     %rsi, %rdi
    add     %rbx, %rdi              # %rdi = &y[2*(s + j + half)] (b)
    mov     %r13, %r14              # %r14 = twiddle pointer
    mov     %r10, %rdx              # %rdx = j (counts down from half)
.Lj:
    cmp     $2, %rdx
    jb      .Lj_scalar

    # ---- AVX: two butterflies (j, j+1) at a time ----
    # twiddles are strided by 'step' entries, so load two 16-byte pieces
    vmovupd (%r14), %xmm0           # [wr_j,  wi_j ]
    vmovupd (%r14,%r11), %xmm1      # [wr_j1, wi_j1]
    vinsertf128 $1, %xmm1, %ymm0, %ymm0   # [wr, wi, wr1, wi1]
    vpermilpd $0, %ymm0, %ymm2      # [wr, wr, wr1, wr1]
    vpermilpd $15, %ymm0, %ymm3     # [wi, wi, wi1, wi1]

    vmovupd (%rdi), %ymm4           # [b0, b1, b0', b1']
    vpermilpd $5, %ymm4, %ymm5      # [b1, b0, b1', b0']
    vmulpd  %ymm4, %ymm2, %ymm6     # [wr*b0, wr*b1, wr1*b0', wr1*b1']
    vmulpd  %ymm5, %ymm3, %ymm8     # [wi*b1, wi*b0, wi1*b1', wi1*b0']
    vxorpd  %ymm7, %ymm8, %ymm8     # [-wi*b1, +wi*b0, ...]
    vaddpd  %ymm8, %ymm6, %ymm6     # [tr, ti, tr', ti']

    vmovupd (%rsi), %ymm9           # [a0, a1, a0', a1']
    vaddpd  %ymm6, %ymm9, %ymm10    # a + t
    vsubpd  %ymm6, %ymm9, %ymm11    # a - t
    vmovupd %ymm10, (%rsi)          # a = a + t
    vmovupd %ymm11, (%rdi)          # b = a_old - t

    add     $32, %rsi
    add     $32, %rdi
    add     %r11, %r14
    add     %r11, %r14              # advance twiddles by 2*16*step bytes
    sub     $2, %rdx
    jnz     .Lj
    jmp     .Lj_done

.Lj_scalar:
    # ---- scalar (SSE2-width) butterfly ----
    vmovddup (%r14), %xmm0          # {wr, wr}
    vmovddup 8(%r14), %xmm1         # {wi, wi}
    vmovupd (%rdi), %xmm2           # (b0, b1)
    vpermilpd $1, %xmm2, %xmm3      # (b1, b0)
    vmulpd  %xmm2, %xmm0, %xmm4     # (wr*b0, wr*b1)
    vmulpd  %xmm3, %xmm1, %xmm5     # (wi*b1, wi*b0)
    vxorpd  %xmm7, %xmm5, %xmm5     # (-wi*b1, +wi*b0)
    vaddpd  %xmm5, %xmm4, %xmm6     # (tr, ti) = (wr*b0-wi*b1, wr*b1+wi*b0)

    vmovupd (%rsi), %xmm8           # (a0, a1)
    vaddpd  %xmm6, %xmm8, %xmm9     # a + t
    vsubpd  %xmm6, %xmm8, %xmm10    # a - t
    vmovupd %xmm9, (%rsi)           # a = a + t
    vmovupd %xmm10, (%rdi)          # b = a_old - t

    add     $16, %rsi
    add     $16, %rdi
    add     %r11, %r14              # next twiddle
    dec     %rdx
    jnz     .Lj

.Lj_done:
    add     %rax, %rcx              # s += len (in bytes)
    dec     %r8
    jnz     .Ls

    add     %r9, %r9                # len *= 2
    jmp     .Lstage

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
.Lend_fft:
    .size   fft, .Lend_fft-fft

    .section .rodata
    .align  32
.Lsignflip:
    # {-0.0, +0.0, -0.0, +0.0} as raw IEEE-754 bit patterns
    .quad   0x8000000000000000      # -0.0
    .quad   0x0000000000000000      # +0.0
    .quad   0x8000000000000000      # -0.0
    .quad   0x0000000000000000      # +0.0
