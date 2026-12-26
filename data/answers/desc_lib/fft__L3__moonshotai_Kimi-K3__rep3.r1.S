    .text
    .globl fft
    .type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y
# Complex values are interleaved {re, im}, element j = 16*j bytes.
# Algorithm: bit-reversal copy x -> y, then iterative radix-2 DIT stages.
# Stage with sub-length len uses twiddle tw[j * (n/len)], j = 0..len/2-1.

fft:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13

    mov    %rcx, %rbx            # rbx = y (frees rcx so cl can be a shift count)

    # ---- bit-reversal copy: y[rev(j)] = x[j] ----
    bsr    %rdi, %r8             # r8 = log2(n)   (n >= 1, power of two)
    lea    .Lrevtab(%rip), %r12  # byte bit-reversal table
    mov    $64, %ecx
    sub    %r8d, %ecx            # cl = 64 - log2(n)
    xor    %r13d, %r13d          # j = 0
.Lcopy:
    mov    %r13, %r9
    xor    %r10d, %r10d
    mov    $8, %r11d
.Lrevbyte:
    movzbl %r9b, %eax
    movzbl (%r12,%rax), %eax     # reverse bits in byte
    shl    $8, %r10
    or     %rax, %r10            # r10 accumulates 64-bit bit reversal of j
    shr    $8, %r9
    dec    %r11d
    jnz    .Lrevbyte
    shr    %cl, %r10             # rev = bit-reverse of low log2(n) bits of j
    mov    %r13, %rax
    shl    $4, %rax              # 16*j
    vmovupd (%rdx,%rax), %xmm0
    shl    $4, %r10              # 16*rev
    vmovupd %xmm0, (%rbx,%r10)
    inc    %r13
    cmp    %rdi, %r13
    jb     .Lcopy

    # ---- FFT stages: len = 2, 4, ..., n ----
    mov    $2, %r8
    cmp    %rdi, %r8
    ja     .Ldone                # n == 1: nothing to do
    vmovupd .Lmask(%rip), %ymm15 # [-.0, +.0, -.0, +.0]

.Lstage:
    mov    %r8, %r9
    shl    $3, %r9               # r9 = (len/2)*16: byte offset between pair
    mov    %rdi, %rax
    xor    %edx, %edx
    div    %r8                   # rax = n/len (power of two, no overflow)
    mov    %rax, %r10            # number of blocks in this stage
    shl    $4, %rax
    mov    %rax, %r11            # twiddle byte stride = (n/len)*16
    mov    %rbx, %r13            # block cursor
    cmp    $32, %r9
    jb     .Lblk0                # len == 2: twiddle is always 1

    # ---- vector stage (len >= 4): two butterflies per iteration ----
.Lblk:
    mov    %r13, %rdx            # p1 = &y[i+j]
    lea    (%r13,%r9), %rbp      # end of this block
    mov    %rsi, %rax            # twiddle pointer
.Linner:
    vmovupd (%rax), %xmm0
    vinsertf128 $1, (%rax,%r11), %ymm0, %ymm0   # w = [tw[j*s], tw[(j+1)*s]]
    vmovupd (%rdx,%r9), %ymm1    # y2 = [y[i+j+h], y[i+j+h+1]]  (a,b)
    vmovupd (%rdx), %ymm2        # u
    vunpcklpd %ymm1, %ymm1, %ymm3               # [a,a | a,a]
    vunpckhpd %ymm1, %ymm1, %ymm1               # [b,b | b,b]
    vshufpd $5, %ymm0, %ymm0, %ymm4             # [w.im, w.re | ...]
    vmulpd  %ymm0, %ymm3, %ymm3                 # [a*wr, a*wi | ...]
    vmulpd  %ymm4, %ymm1, %ymm1                 # [b*wi, b*wr | ...]
    vxorpd  %ymm15, %ymm1, %ymm1                # [-b*wi, b*wr | ...]
    vaddpd  %ymm1, %ymm3, %ymm1                 # v = y2 * w
    vaddpd  %ymm1, %ymm2, %ymm3                 # u + v
    vsubpd  %ymm1, %ymm2, %ymm2                 # u - v
    vmovupd %ymm3, (%rdx)
    vmovupd %ymm2, (%rdx,%r9)
    add    $32, %rdx
    add    %r11, %rax
    add    %r11, %rax
    cmp    %rbp, %rdx
    jb     .Linner
    add    %r9, %r13
    add    %r9, %r13             # next block: advance len*16 bytes
    dec    %r10
    jnz    .Lblk
    jmp    .Lnextstage

    # ---- first stage (len == 2): w == 1, pure add/sub ----
.Lblk0:
    vmovupd (%r13), %xmm0        # u
    vmovupd (%r13,%r9), %xmm1    # v
    vaddpd %xmm1, %xmm0, %xmm2
    vsubpd %xmm1, %xmm0, %xmm0
    vmovupd %xmm2, (%r13)
    vmovupd %xmm0, (%r13,%r9)
    add    %r9, %r13
    add    %r9, %r13
    dec    %r10
    jnz    .Lblk0

.Lnextstage:
    add    %r8, %r8
    cmp    %rdi, %r8
    jbe    .Lstage

.Ldone:
    vzeroupper
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
    .size fft, .-fft

    .section .rodata
    .p2align 5
.Lmask:
    .quad 0x8000000000000000
    .quad 0x0000000000000000
    .quad 0x8000000000000000
    .quad 0x0000000000000000

# revbyte[i] = bit-reversed i (256 entries)
.Lrevtab:
    .byte 0,128,64,192,32,160,96,224,16,144,80,208,48,176,112,240
    .byte 8,136,72,200,40,168,104,232,24,152,88,216,56,184,120,248
    .byte 4,132,68,196,36,164,100,228,20,148,84,212,52,180,116,244
    .byte 12,140,76,204,44,172,108,236,28,156,92,220,60,188,124,252
    .byte 2,130,66,194,34,162,98,226,18,146,82,210,50,178,114,242
    .byte 10,138,74,202,42,170,106,234,26,154,90,218,58,186,122,250
    .byte 6,134,70,198,38,166,102,230,22,150,86,214,54,182,118,246
    .byte 14,142,78,206,46,174,110,238,30,158,94,222,62,190,126,254
    .byte 1,129,65,193,33,161,97,225,17,145,81,209,49,177,113,241
    .byte 9,137,73,201,41,169,105,233,25,153,89,217,57,185,121,249
    .byte 5,133,69,197,37,165,101,229,21,149,85,213,53,181,117,245
    .byte 13,141,77,205,45,173,109,237,29,157,93,221,61,189,125,253
    .byte 3,131,67,195,35,163,99,227,19,147,83,211,51,179,115,243
    .byte 11,139,75,203,43,171,107,235,27,155,91,219,59,187,123,251
    .byte 7,135,71,199,39,167,103,231,23,151,87,215,55,183,119,247
    .byte 15,143,79,207,47,175,111,239,31,159,95,223,63,191,127,255

    .section .note.GNU-stack,"",@progbits
