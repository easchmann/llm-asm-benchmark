    .text
    .globl  trmv
    .type   trmv, @function

trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    movq    %rsi, %r8               # r8 = current row of L
    movq    %rdi, %rsi
    shlq    $3, %rsi                # rsi = row stride in bytes
    xorl    %r9d, %r9d              # r9 = row index i

.Lrow:
    leaq    1(%r9), %rax            # rax = number of terms, i + 1
    movq    %r8, %r10               # current element of L
    movq    %rdx, %r11              # current element of x
    vxorpd  %ymm0, %ymm0, %ymm0     # vector accumulator

    cmpq    $4, %rax
    jb      .Lreduce

.Lvector_loop:
    vmovupd (%r10), %ymm1
    vmulpd  (%r11), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $32, %r10
    addq    $32, %r11
    subq    $4, %rax
    cmpq    $4, %rax
    jae     .Lvector_loop

.Lreduce:
    # Reduce the four vector lanes to a scalar in xmm0[0].
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    testq   %rax, %rax
    jz      .Lstore

.Lscalar_tail:
    vmovsd  (%r10), %xmm1
    vmulsd  (%r11), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    addq    $8, %r10
    addq    $8, %r11
    decq    %rax
    jnz     .Lscalar_tail

.Lstore:
    vmovsd  %xmm0, (%rcx,%r9,8)
    incq    %r9
    addq    %rsi, %r8
    cmpq    %rdi, %r9
    jb      .Lrow

    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
