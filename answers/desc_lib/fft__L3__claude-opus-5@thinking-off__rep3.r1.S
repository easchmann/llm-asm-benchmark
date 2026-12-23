/* call-id: 763137 */
    .text
    .globl  fft
    .type   fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y
#
# Iterative radix-2 decimation-in-time Cooley-Tukey FFT:
#   1. bit-reversal permutation copy  y[rev(j)] = x[j]
#   2. stage len=2 (trivial twiddle w=1)
#   3. stages len=4,8,...,n, two complex butterflies per AVX iteration
#      twiddle for index k of a stage of length "len" is tw[k * (n/len)]

fft:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdx, %rbx                      # x
    movq    %rcx, %rbp                      # y

    cmpq    $1, %rdi
    jne     .Lbig
    movupd  (%rbx), %xmm0                   # n == 1: plain copy
    movupd  %xmm0, (%rbp)
    jmp     .Lret

.Lbig:
    #-----------------------------------------------------------
    # bit-reversal permutation copy:  y[rev(j)] = x[j]
    # rev is maintained incrementally (add n/2 with carries going down)
    #-----------------------------------------------------------
    xorq    %r9, %r9                        # j   = 0
    xorq    %r10, %r10                      # rev = 0
.Lbr_loop:
    movq    %r9, %rax
    shlq    $4, %rax
    movupd  (%rbx,%rax), %xmm0
    movq    %r10, %rdx
    shlq    $4, %rdx
    movupd  %xmm0, (%rbp,%rdx)

    movq    %rdi, %rcx
    shrq    $1, %rcx                        # mask = n/2
.Lbr_inc:
    xorq    %rcx, %r10
    testq   %rcx, %r10
    jnz     .Lbr_next
    shrq    $1, %rcx
    jnz     .Lbr_inc
.Lbr_next:
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lbr_loop

    #-----------------------------------------------------------
    # stage len = 2 :  (a,b) -> (a+b, a-b)
    #-----------------------------------------------------------
    movq    %rbp, %rax
    movq    %rdi, %rcx
    shrq    $1, %rcx                        # n/2 blocks of 32 bytes
.Ls2:
    vmovupd (%rax), %ymm0                   # [ a | b ]
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1   # [ b | a ]
    vaddpd  %ymm1, %ymm0, %ymm2             # [ a+b | b+a ]
    vsubpd  %ymm0, %ymm1, %ymm3             # [ b-a | a-b ]
    vblendpd $0x0C, %ymm3, %ymm2, %ymm0     # [ a+b | a-b ]
    vmovupd %ymm0, (%rax)
    addq    $32, %rax
    decq    %rcx
    jnz     .Ls2

    cmpq    $2, %rdi
    je      .Lfin

    #-----------------------------------------------------------
    # stages len = 4, 8, ... , n
    #   r11 = len, r12 = half*16 (byte offset), r13 = s = n/len,
    #   r14 = 16*s (twiddle byte stride)
    #   number of blocks per stage = n/len = s
    #-----------------------------------------------------------
    movq    $4, %r11                        # len = 4
    movq    %rdi, %r13
    shrq    $2, %r13                        # s = n/4
.Lstage:
    movq    %r11, %r12
    shlq    $3, %r12                        # half*16 = len*8 bytes
    movq    %r13, %r14
    shlq    $4, %r14                        # twiddle byte stride = 16*s

    movq    %rbp, %rax                      # block pointer
    movq    %r13, %r15                      # block counter
.Lblock:
    movq    %rsi, %rcx                      # twiddle pointer
    movq    %rax, %r9                       # pointer to a[k]
    leaq    (%rax,%r12), %r10               # pointer to b[k]
    movq    %r11, %rdx
    shrq    $2, %rdx                        # pair count = half/2 = len/4
.Lkloop:
    vmovupd (%r9), %ymm0                        # A = [a0 | a1]
    vmovupd (%r10), %ymm1                       # B = [b0 | b1]
    vmovupd (%rcx), %xmm2                       # w0
    vinsertf128 $1, (%rcx,%r14), %ymm2, %ymm2   # W = [w0 | w1]

    vmovddup %ymm2, %ymm3                   # real parts duplicated
    vshufpd $0x0F, %ymm2, %ymm2, %ymm4      # imag parts duplicated
    vshufpd $0x05, %ymm1, %ymm1, %ymm5      # B with re/im swapped
    vmulpd  %ymm1, %ymm3, %ymm6             # [wr*br , wr*bi]
    vmulpd  %ymm5, %ymm4, %ymm7             # [wi*bi , wi*br]
    vaddsubpd %ymm7, %ymm6, %ymm1           # W*B

    vaddpd  %ymm1, %ymm0, %ymm2             # A + W*B
    vsubpd  %ymm1, %ymm0, %ymm3             # A - W*B
    vmovupd %ymm2, (%r9)
    vmovupd %ymm3, (%r10)

    addq    $32, %r9
    addq    $32, %r10
    leaq    (%rcx,%r14,2), %rcx             # advance two twiddles
    decq    %rdx
    jnz     .Lkloop

    movq    %r11, %rcx
    shlq    $4, %rcx                        # block size in bytes
    addq    %rcx, %rax
    decq    %r15
    jnz     .Lblock

    shlq    $1, %r11                        # len *= 2
    shrq    $1, %r13                        # s   /= 2
    cmpq    %rdi, %r11
    jbe     .Lstage

.Lfin:
    vzeroupper
.Lret:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   fft, .-fft
    .section .note.GNU-stack,"",@progbits
