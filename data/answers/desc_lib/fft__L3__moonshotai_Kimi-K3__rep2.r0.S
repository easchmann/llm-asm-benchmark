    .text
    .p2align 4
    .globl  fft
    .type   fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
#   rdi = n, rsi = tw, rdx = x, rcx = y
# Complex numbers are interleaved (re,im), one complex = 16 bytes.
# Iterative radix-2 DIT FFT: bit-reversal copy, then one add/sub pass
# (len=2, twiddle is 1), then len = 4..n with AVX doing 2 butterflies
# per iteration.

fft:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    cmpq    $1, %rdi
    je      .Lcopy1

    # ---- bit-reversal copy: y[rev(i)] = x[i] ----
    # r8 = rev, r9 = bit, r10 = element count, rdx walks through x
    movq    %rdi, %r10
    xorl    %r8d, %r8d
.Lbr_loop:
    vmovupd (%rdx), %xmm0
    movq    %r8, %rax
    shlq    $4, %rax                # 16*rev
    vmovupd %xmm0, (%rcx,%rax)
    addq    $16, %rdx
    movq    %rdi, %r9
    shrq    $1, %r9                 # bit = n/2
.Lbr_bit:
    testq   %r9, %r8
    jz      .Lbr_set
    xorq    %r9, %r8
    shrq    $1, %r9
    jmp     .Lbr_bit
.Lbr_set:
    xorq    %r9, %r8                # rev += bit
    subq    $1, %r10
    jnz     .Lbr_loop

    # ---- stage len = 2: twiddle factor is 1, butterfly is a+b / a-b ----
    # one ymm holds exactly one block [a ; b]
    movq    %rdi, %r10
    shlq    $4, %r10                # total bytes = 16*n
    xorl    %r8d, %r8d              # byte offset
    .p2align 4
.Llen2_loop:
    vmovupd (%rcx,%r8), %ymm0           # [a ; b]
    vperm2f128 $1, %ymm0, %ymm0, %ymm1  # [b ; a]
    vxorpd  .Lm_negb(%rip), %ymm0, %ymm0 # [a ; -b]
    vaddpd  %ymm1, %ymm0, %ymm0         # [a+b ; a-b]
    vmovupd %ymm0, (%rcx,%r8)
    addq    $32, %r8
    cmpq    %r10, %r8
    jb      .Llen2_loop

    # ---- stages len = 4, 8, ..., n ----
    # rbx = len, rbp = half = len/2, r12 = twiddle stride in bytes (16*n/len)
    # r13 = i (block start, complex index)
    # r14 = pa, r15 = pb, rdx = twiddle pointer, rax = pair counter
    movl    $4, %ebx
    cmpq    %rdi, %rbx
    ja      .Ldone
.Lstage:
    movq    %rbx, %rbp
    shrq    $1, %rbp                # half = len/2
    movq    %rdi, %rax
    xorl    %edx, %edx
    divq    %rbx                    # rax = n/len = twiddle index stride
    shlq    $4, %rax
    movq    %rax, %r12              # stride in bytes
    xorl    %r13d, %r13d            # i = 0
.Lblock:
    movq    %r13, %r14
    shlq    $4, %r14
    addq    %rcx, %r14              # pa = y + 16*i
    movq    %rbp, %r15
    shlq    $4, %r15
    addq    %r14, %r15              # pb = pa + 16*half
    movq    %rsi, %rdx              # twptr = tw
    movq    %rbp, %rax
    shrq    $1, %rax                # half/2 iterations (two butterflies each)
    .p2align 4
.Linner:
    vmovupd (%r15), %ymm1                   # b   = [br0,bi0 | br1,bi1]
    vmovupd (%rdx), %xmm0
    vinsertf128 $1, (%rdx,%r12), %ymm0, %ymm0  # w = [w_j ; w_{j+1}]
    vpermilpd $0,  %ymm1, %ymm2             # [br,br] per lane
    vpermilpd $15, %ymm1, %ymm3             # [bi,bi] per lane
    vpermilpd $5,  %ymm0, %ymm4             # [wi,wr] per lane
    vmulpd  %ymm2, %ymm0, %ymm0             # [wr*br, wi*br]
    vmulpd  %ymm3, %ymm4, %ymm4             # [wi*bi, wr*bi]
    vxorpd  .Lm_cmul(%rip), %ymm4, %ymm4    # [-wi*bi, wr*bi]
    vaddpd  %ymm4, %ymm0, %ymm0             # t = w*b
    vmovupd (%r14), %ymm1                   # a
    vaddpd  %ymm0, %ymm1, %ymm2             # a+t
    vsubpd  %ymm0, %ymm1, %ymm1             # a-t
    vmovupd %ymm2, (%r14)
    vmovupd %ymm1, (%r15)
    addq    $32, %r14
    addq    $32, %r15
    leaq    (%rdx,%r12,2), %rdx             # advance by 2 twiddles
    subq    $1, %rax
    jnz     .Linner
    addq    %rbx, %r13                      # i += len
    cmpq    %rdi, %r13
    jb      .Lblock
    addq    %rbx, %rbx                      # len *= 2
    cmpq    %rdi, %rbx
    jbe     .Lstage

.Ldone:
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.Lcopy1:                            # n == 1: y[0] = x[0]
    vmovupd (%rdx), %xmm0
    vmovupd %xmm0, (%rcx)
    jmp     .Ldone

    .size   fft, .-fft

    .section .rodata
    .p2align 5
.Lm_cmul:       # xor sign mask: negate the low double of each 128-bit lane
    .quad   0x8000000000000000
    .quad   0x0000000000000000
    .quad   0x8000000000000000
    .quad   0x0000000000000000
.Lm_negb:       # xor sign mask: negate the high 128-bit lane
    .quad   0x0000000000000000
    .quad   0x0000000000000000
    .quad   0x8000000000000000
    .quad   0x8000000000000000

    .section .note.GNU-stack,"",@progbits
