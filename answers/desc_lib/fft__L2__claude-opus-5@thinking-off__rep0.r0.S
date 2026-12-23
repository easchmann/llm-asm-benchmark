    .text
    .globl fft
    .type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y
#
# Iterative radix-2 decimation-in-time FFT:
#   1) bit-reversal permuted copy  y[rev(j)] = x[j]
#   2) log2(n) butterfly stages with half-size h = 1, 2, 4, ..., n/2
#      twiddle for position j of a block is tw[j * (n/(2h))]

fft:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    cmpq    $1, %rdi
    jne     .Lnot_trivial

    # n == 1 : y[0] = x[0]
    movupd  (%rdx), %xmm0
    movupd  %xmm0, (%rcx)
    jmp     .Ldone

.Lnot_trivial:

#--------------------------------------------------------------------
# bit-reversal copy :  y[rev(j)] = x[j]
#   r8 = j, r9 = rev(j)
#--------------------------------------------------------------------
    xorq    %r8, %r8
    xorq    %r9, %r9

.Lbr_loop:
    movq    %r8, %rax
    shlq    $4, %rax                # j * 16
    movupd  (%rdx,%rax), %xmm0
    movq    %r9, %rax
    shlq    $4, %rax                # rev * 16
    movupd  %xmm0, (%rcx,%rax)

    incq    %r8
    cmpq    %rdi, %r8
    jae     .Lbr_done

    # incremental reversed-counter increment (carry propagates downward)
    movq    %rdi, %r10
    shrq    $1, %r10                # mask = highest bit = n/2
.Lbr_carry:
    testq   %r10, %r9
    jz      .Lbr_set
    xorq    %r10, %r9               # clear bit, carry to next lower bit
    shrq    $1, %r10
    jmp     .Lbr_carry
.Lbr_set:
    orq     %r10, %r9
    jmp     .Lbr_loop
.Lbr_done:

#--------------------------------------------------------------------
# stage h = 1 : twiddle factor is 1
#   for each pair:  (a, b) -> (a + b, a - b)
#--------------------------------------------------------------------
    xorq    %r8, %r8                # byte offset
    movq    %rdi, %rax
    shlq    $4, %rax                # total bytes = n * 16
    cmpq    $4, %rdi
    jb      .Lh1_tail

.Lh1_loop4:
    vmovupd (%rcx,%r8), %ymm0               # a0 , b0
    vmovupd 32(%rcx,%r8), %ymm1             # a1 , b1
    vperm2f128 $0x20, %ymm1, %ymm0, %ymm2   # a0 , a1
    vperm2f128 $0x31, %ymm1, %ymm0, %ymm3   # b0 , b1
    vaddpd  %ymm3, %ymm2, %ymm4             # a0+b0 , a1+b1
    vsubpd  %ymm3, %ymm2, %ymm5             # a0-b0 , a1-b1
    vperm2f128 $0x20, %ymm5, %ymm4, %ymm0   # a0+b0 , a0-b0
    vperm2f128 $0x31, %ymm5, %ymm4, %ymm1   # a1+b1 , a1-b1
    vmovupd %ymm0, (%rcx,%r8)
    vmovupd %ymm1, 32(%rcx,%r8)
    addq    $64, %r8
    cmpq    %rax, %r8
    jb      .Lh1_loop4
    jmp     .Lh1_done

.Lh1_tail:                          # n == 2
    movupd  (%rcx), %xmm0
    movupd  16(%rcx), %xmm1
    movapd  %xmm0, %xmm2
    addpd   %xmm1, %xmm0
    subpd   %xmm1, %xmm2
    movupd  %xmm0, (%rcx)
    movupd  %xmm2, 16(%rcx)
.Lh1_done:

    cmpq    $2, %rdi
    je      .Ldone_vz

#--------------------------------------------------------------------
# stages h = 2, 4, ..., n/2
#   rbx = h (complex elements)
#   r12 = twiddle stride (complex elements) = n / (2h)
#--------------------------------------------------------------------
    movq    $2, %rbx
    movq    %rdi, %r12
    shrq    $2, %r12                # n / 4

.Lstage:
    movq    %rbx, %r13
    shlq    $4, %r13                # hb    = h * 16 bytes
    movq    %r13, %r14
    addq    %r14, %r14              # blkb  = 2 * hb
    movq    %r12, %r15
    shlq    $4, %r15                # twiddle stride in bytes

    movq    %rdi, %r10
    shlq    $4, %r10                # total bytes
    xorq    %rbp, %rbp              # block base byte offset

.Lblock:
    xorq    %r11, %r11              # j byte offset inside half-block
    xorq    %r9, %r9                # twiddle byte offset

.Linner:
    leaq    (%rsi,%r9), %rax
    vmovupd (%rax), %xmm6                   # wr0 , wi0
    vmovupd (%rax,%r15), %xmm7              # wr1 , wi1
    vinsertf128 $1, %xmm7, %ymm6, %ymm6     # wr0,wi0,wr1,wi1
    vunpcklpd %ymm6, %ymm6, %ymm8           # wr0,wr0,wr1,wr1
    vunpckhpd %ymm6, %ymm6, %ymm9           # wi0,wi0,wi1,wi1

    leaq    (%rcx,%rbp), %rax
    addq    %r11, %rax                      # &y[blockbase + j]
    vmovupd (%rax), %ymm0                   # a  = ar0,ai0,ar1,ai1
    vmovupd (%rax,%r13), %ymm1              # b  = br0,bi0,br1,bi1

    vshufpd $0x5, %ymm1, %ymm1, %ymm2       # bi0,br0,bi1,br1
    vmulpd  %ymm8, %ymm1, %ymm3             # wr*br , wr*bi
    vmulpd  %ymm9, %ymm2, %ymm4             # wi*bi , wi*br
    vaddsubpd %ymm4, %ymm3, %ymm3           # wr*br-wi*bi , wr*bi+wi*br

    vaddpd  %ymm3, %ymm0, %ymm5
    vsubpd  %ymm3, %ymm0, %ymm10
    vmovupd %ymm5, (%rax)
    vmovupd %ymm10, (%rax,%r13)

    addq    $32, %r11
    addq    %r15, %r9
    addq    %r15, %r9
    cmpq    %r13, %r11
    jb      .Linner

    addq    %r14, %rbp
    cmpq    %r10, %rbp
    jb      .Lblock

    addq    %rbx, %rbx              # h *= 2
    shrq    $1, %r12                # stride /= 2
    cmpq    %rdi, %rbx
    jb      .Lstage

.Ldone_vz:
    vzeroupper
.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
