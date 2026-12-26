    .globl fft
    .text
fft:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    movq    %rdi, %r12      # n
    movq    %rsi, %r13      # tw
    movq    %rdx, %r14      # x
    movq    %rcx, %r15      # y

    # compute bits: smallest bits such that (1<<bits) >= n
    xorq    %r8, %r8
    movq    $1, %rax
.bits_loop:
    cmpq    %r12, %rax
    jge     .bits_done
    incq    %r8
    addq    %rax, %rax
    jmp     .bits_loop
.bits_done:

    # bit-reversal permutation copy: y[2*r] = x[2*i], y[2*r+1] = x[2*i+1]
    xorq    %r9, %r9            # i = 0
.perm_loop:
    cmpq    %r12, %r9
    jge     .perm_done

    movq    %r9, %rax           # tmp = i
    xorq    %r10, %r10          # r = 0
    movq    %r8, %rcx           # counter = bits
.rev_loop:
    testq   %rcx, %rcx
    jz      .rev_done
    movq    %rax, %rdx
    andq    $1, %rdx
    shlq    $1, %r10
    orq     %rdx, %r10
    shrq    $1, %rax
    decq    %rcx
    jmp     .rev_loop
.rev_done:

    movq    %r9, %rax
    addq    %rax, %rax          # 2*i
    movq    %r10, %rdx
    addq    %rdx, %rdx          # 2*r

    movsd   (%r14,%rax,8), %xmm0
    movsd   8(%r14,%rax,8), %xmm1
    movsd   %xmm0, (%r15,%rdx,8)
    movsd   %xmm1, 8(%r15,%rdx,8)

    incq    %r9
    jmp     .perm_loop
.perm_done:

    # iterative FFT
    movq    $2, %rbx            # len
.outer_loop:
    cmpq    %r12, %rbx
    jg      .outer_done

    movq    %rbx, %r8
    shrq    $1, %r8             # half = len/2

    movq    %r12, %rax
    xorq    %rdx, %rdx
    divq    %rbx
    movq    %rax, %r9           # step = n/len

    xorq    %r10, %r10          # s = 0
.mid_loop:
    cmpq    %r12, %r10
    jge     .mid_done

    xorq    %r11, %r11          # j = 0
.inner_loop:
    cmpq    %r8, %r11
    jge     .inner_done

    movq    %r10, %rax
    addq    %r11, %rax          # sj = s + j
    movq    %rax, %rdx
    shlq    $4, %rdx
    leaq    (%r15,%rdx), %rsi   # a_addr

    addq    %r8, %rax           # sj + half
    shlq    $4, %rax
    leaq    (%r15,%rax), %rdi   # b_addr

    movq    %r11, %rax
    imulq   %r9, %rax           # idx = j*step
    shlq    $4, %rax
    leaq    (%r13,%rax), %rcx   # twiddle addr

    movsd   (%rcx), %xmm0       # wr
    movsd   8(%rcx), %xmm1      # wi
    movsd   (%rdi), %xmm2       # b0
    movsd   8(%rdi), %xmm3      # b1
    movsd   (%rsi), %xmm6       # a0
    movsd   8(%rsi), %xmm7      # a1

    movsd   %xmm0, %xmm4
    mulsd   %xmm2, %xmm4        # wr*b0
    movsd   %xmm1, %xmm5
    mulsd   %xmm3, %xmm5        # wi*b1
    subsd   %xmm5, %xmm4        # tr

    movsd   %xmm0, %xmm8
    mulsd   %xmm3, %xmm8        # wr*b1
    movsd   %xmm1, %xmm9
    mulsd   %xmm2, %xmm9        # wi*b0
    addsd   %xmm9, %xmm8        # ti

    movsd   %xmm6, %xmm10
    subsd   %xmm4, %xmm10       # a0 - tr -> new b0
    movsd   %xmm7, %xmm11
    subsd   %xmm8, %xmm11       # a1 - ti -> new b1

    addsd   %xmm4, %xmm6        # a0 + tr -> new a0
    addsd   %xmm8, %xmm7        # a1 + ti -> new a1

    movsd   %xmm6, (%rsi)
    movsd   %xmm7, 8(%rsi)
    movsd   %xmm10, (%rdi)
    movsd   %xmm11, 8(%rdi)

    incq    %r11
    jmp     .inner_loop
.inner_done:
    addq    %rbx, %r10
    jmp     .mid_loop
.mid_done:
    shlq    $1, %rbx
    jmp     .outer_loop
.outer_done:

    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
