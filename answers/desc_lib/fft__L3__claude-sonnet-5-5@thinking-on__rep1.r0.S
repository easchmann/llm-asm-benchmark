    .text
    .globl fft
    .type fft, @function
# rdi=n, rsi=tw, rdx=x, rcx=y
fft:
    pushq   %r12
    pushq   %r13
    bsfq    %rdi, %r8            # log2(n)
    xorq    %r9, %r9             # j
1:
    cmpq    %rdi, %r9
    jae     4f
    movq    %r9, %r10
    xorq    %r11, %r11
    movq    %r8, %rax
    testq   %rax, %rax
    jz      3f
2:
    shrq    $1, %r10             # CF = low bit
    adcq    %r11, %r11           # r11 = r11*2 + CF
    decq    %rax
    jnz     2b
3:
    movq    %r9, %rax
    shlq    $4, %rax
    movupd  (%rdx,%rax), %xmm0
    shlq    $4, %r11
    movupd  %xmm0, (%rcx,%r11)
    incq    %r9
    jmp     1b
4:
    movq    $2, %r8              # len
    movq    %rdi, %r10
    shrq    $1, %r10             # stride = n/len
5:
    cmpq    %rdi, %r8
    ja      9f
    movq    %r8, %r9
    shrq    $1, %r9              # half
    movq    %r9, %r13
    shlq    $4, %r13             # half in bytes
    xorq    %r11, %r11           # i
6:
    cmpq    %rdi, %r11
    jae     10f
    xorq    %rax, %rax           # k
7:
    cmpq    %r9, %rax
    jae     8f
    movq    %rax, %rdx
    imulq   %r10, %rdx
    shlq    $4, %rdx
    leaq    (%r11,%rax), %r12
    shlq    $4, %r12
    addq    %rcx, %r12
    movupd  (%r12,%r13), %xmm0   # b
    movupd  (%rsi,%rdx), %xmm1   # w
    movapd  %xmm1, %xmm2
    unpcklpd %xmm2, %xmm2        # (wr,wr)
    unpckhpd %xmm1, %xmm1        # (wi,wi)
    mulpd   %xmm0, %xmm2         # (br*wr, bi*wr)
    shufpd  $1, %xmm0, %xmm0     # (bi, br)
    mulpd   %xmm1, %xmm0         # (bi*wi, br*wi)
    vaddsubpd %xmm0, %xmm2, %xmm2 # (br*wr-bi*wi, bi*wr+br*wi)
    movupd  (%r12), %xmm3        # u
    vaddpd  %xmm2, %xmm3, %xmm4
    vsubpd  %xmm2, %xmm3, %xmm5
    movupd  %xmm4, (%r12)
    movupd  %xmm5, (%r12,%r13)
    incq    %rax
    jmp     7b
8:
    addq    %r8, %r11
    jmp     6b
10:
    shlq    $1, %r8
    shrq    $1, %r10
    jmp     5b
9:
    popq    %r13
    popq    %r12
    ret
    .size fft, .-fft
    .section .note.GNU-stack,"",@progbits
