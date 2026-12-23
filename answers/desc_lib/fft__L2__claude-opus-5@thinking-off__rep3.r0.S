    .text
    .globl fft
    .type fft, @function

# void fft(long n, const double *tw, const double *x, double *y)
# rdi = n, rsi = tw, rdx = x, rcx = y

fft:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    cmpq    $1, %rdi
    jne     .Lgeneral

    # n == 1: y[0] = x[0]
    movupd  (%rdx), %xmm0
    movupd  %xmm0, (%rcx)
    jmp     .Ldone

.Lgeneral:
    #-------------------------------------------------
    # Step 1: bit-reversal permutation copy x -> y
    #   for i = 0 .. n-1:  y[rev(i)] = x[i]
    # rev is maintained incrementally in %r8
    #-------------------------------------------------
    xorq    %r8, %r8            # rev = 0
    xorq    %r9, %r9            # i = 0
    movq    %rdi, %r10
    shrq    $1, %r10            # n/2  (>=1)
.Lbitrev:
    # y[rev] = x[i]
    movq    %r8, %rax
    shlq    $4, %rax
    movq    %r9, %r11
    shlq    $4, %r11
    movupd  (%rdx,%r11), %xmm0
    movupd  %xmm0, (%rcx,%rax)

    # increment reversed counter:  standard trick
    movq    %r10, %r11          # mask = n/2
.Lrevinc:
    testq   %r11, %r8
    jz      .Lrevinc_done
    xorq    %r11, %r8           # clear this bit
    shrq    $1, %r11
    jmp     .Lrevinc
.Lrevinc_done:
    orq     %r11, %r8

    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lbitrev

    #-------------------------------------------------
    # Step 2: stage h = 1  (twiddle == 1)
    #   for i = 0, 2, 4, ... (complex index step 2):
    #     a = y[i], b = y[i+1]; y[i] = a+b; y[i+1] = a-b
    #-------------------------------------------------
    xorq    %r9, %r9            # byte offset
    movq    %rdi, %rax
    shlq    $4, %rax            # total bytes = n*16
.Lstage1:
    movupd  (%rcx,%r9), %xmm0           # a
    movupd  16(%rcx,%r9), %xmm1         # b
    movapd  %xmm0, %xmm2
    addpd   %xmm1, %xmm0
    subpd   %xmm1, %xmm2
    movupd  %xmm0, (%rcx,%r9)
    movupd  %xmm2, 16(%rcx,%r9)
    addq    $32, %r9
    cmpq    %rax, %r9
    jb      .Lstage1

    cmpq    $2, %rdi
    je      .Ldone

    #-------------------------------------------------
    # Step 3: stages h = 2, 4, ..., n/2
    #   step = n / (2h)   (twiddle stride, complex elems)
    #   block length = 2h complex
    #-------------------------------------------------
    movq    $2, %r12            # h
.Louter:
    # step = n / (2*h)
    movq    %rdi, %r13
    shrq    $1, %r13
    xorq    %rdx, %rdx          # (x no longer needed)
    movq    %r13, %rax
    xorq    %rdx, %rdx
    divq    %r12                # rax = (n/2)/h = step
    movq    %rax, %r13          # step (complex elements)
    shlq    $4, %r13            # step in bytes

    movq    %r12, %r14
    shlq    $4, %r14            # h in bytes  (offset from a to b)
    movq    %r14, %r15
    addq    %r14, %r15          # 2h in bytes = block stride

    movq    %rdi, %rbx
    shlq    $4, %rbx            # n*16 total bytes

    xorq    %rbp, %rbp          # base byte offset of current block
.Lblock:
    xorq    %r9, %r9            # j byte offset within half-block
    xorq    %r10, %r10          # twiddle byte offset = j*step
.Linner:
    # pointer to a: rcx + rbp + r9 ; pointer to b: + r14
    leaq    (%rcx,%rbp), %rax
    addq    %r9, %rax

    # load two twiddles: tw[m], tw[m+step]
    movq    %r10, %r11
    vmovupd (%rsi,%r11), %xmm3          # [wr0, wi0]
    addq    %r13, %r11
    vinsertf128 $1, (%rsi,%r11), %ymm3, %ymm3   # [wr0,wi0,wr1,wi1]

    vmovupd (%rax,%r14), %ymm1          # b = [br0,bi0,br1,bi1]
    vmovupd (%rax), %ymm0               # a

    vmovddup %ymm3, %ymm4               # [wr0,wr0,wr1,wr1]
    vpermilpd $0x0f, %ymm3, %ymm5       # [wi0,wi0,wi1,wi1]
    vpermilpd $0x05, %ymm1, %ymm6       # [bi0,br0,bi1,br1]
    vmulpd   %ymm4, %ymm1, %ymm7        # [br*wr, bi*wr]
    vmulpd   %ymm5, %ymm6, %ymm8        # [bi*wi, br*wi]
    vaddsubpd %ymm8, %ymm7, %ymm1       # b*w

    vaddpd   %ymm1, %ymm0, %ymm2
    vsubpd   %ymm1, %ymm0, %ymm9
    vmovupd  %ymm2, (%rax)
    vmovupd  %ymm9, (%rax,%r14)

    addq    $32, %r9                    # 2 complex
    addq    %r13, %r10
    addq    %r13, %r10                  # twiddle advances 2*step
    cmpq    %r14, %r9
    jb      .Linner

    addq    %r15, %rbp
    cmpq    %rbx, %rbp
    jb      .Lblock

    shlq    $1, %r12
    movq    %rdi, %rax
    shrq    $1, %rax
    cmpq    %rax, %r12
    jbe     .Louter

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
