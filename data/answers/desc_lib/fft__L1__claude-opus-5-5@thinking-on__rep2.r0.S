    .text
    .globl fft
    .type fft, @function
# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y
fft:
    pushq   %rbx
    pushq   %r12

    bsfq    %rdi, %r8               # r8 = log2(n)

    # ---- bit-reversed copy x -> y ----
    xorq    %r9, %r9                # i = 0
.Lcopy:
    cmpq    %rdi, %r9
    jae     .Lcopy_done
    movq    %r9, %r10               # src bits
    xorq    %r11, %r11              # reversed
    movq    %r8, %rax               # bit count
    testq   %rax, %rax
    jz      .Lrev_done
.Lrev:
    shrq    $1, %r10                # CF = low bit
    adcq    %r11, %r11              # r11 = 2*r11 + CF
    decq    %rax
    jnz     .Lrev
.Lrev_done:
    movq    %r9, %r10
    shlq    $4, %r10
    shlq    $4, %r11
    vmovupd (%rdx,%r10), %xmm0
    vmovupd %xmm0, (%rcx,%r11)
    incq    %r9
    jmp     .Lcopy
.Lcopy_done:

    # ---- butterfly stages ----
    shlq    $4, %rdi                # rdi = n*16 (bytes)
    leaq    (%rcx,%rdi), %rdx       # rdx = end of y
    movq    $16, %r9                # halfbytes = 16 (half = 1)
    movq    %rdi, %r10
    shrq    $1, %r10                # tw step bytes = (n/2)*16

.Lstage:
    cmpq    %rdi, %r9
    jae     .Ldone
    movq    %rcx, %rax              # block pointer
.Lblock:
    cmpq    %rdx, %rax
    jae     .Lstage_done
    movq    %rax, %r11              # a pointer
    leaq    (%rax,%r9), %rbx        # inner end
    movq    %rsi, %r12              # tw pointer
.Linner:
    vmovupd   (%r11,%r9), %xmm0     # b = [br, bi]
    vmovddup  (%r12), %xmm1         # [tr, tr]
    vmovddup  8(%r12), %xmm2        # [ti, ti]
    vpermilpd $1, %xmm0, %xmm3      # [bi, br]
    vmulpd    %xmm1, %xmm0, %xmm0   # [br*tr, bi*tr]
    vmulpd    %xmm2, %xmm3, %xmm3   # [bi*ti, br*ti]
    vaddsubpd %xmm3, %xmm0, %xmm0   # [br*tr - bi*ti, bi*tr + br*ti]
    vmovupd   (%r11), %xmm4         # a
    vaddpd    %xmm0, %xmm4, %xmm5
    vsubpd    %xmm0, %xmm4, %xmm6
    vmovupd   %xmm5, (%r11)
    vmovupd   %xmm6, (%r11,%r9)
    addq    $16, %r11
    addq    %r10, %r12
    cmpq    %rbx, %r11
    jb      .Linner
    leaq    (%rax,%r9,2), %rax
    jmp     .Lblock
.Lstage_done:
    addq    %r9, %r9
    shrq    $1, %r10
    jmp     .Lstage

.Ldone:
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
