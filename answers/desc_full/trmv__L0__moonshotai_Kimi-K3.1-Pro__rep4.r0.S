    .text
    .globl  trmv
    .type   trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    leaq    (,%rdi,8), %r8          # row size in bytes
    xorl    %r9d, %r9d              # i = 0

    .p2align 4
.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0     # four vector accumulators
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    leaq    1(%r9), %r10            # number of terms in this row: i + 1
    movq    %rsi, %rax              # current row element
    movq    %rdx, %r11              # current x element

    cmpq    $16, %r10
    jb      .Lcheck_vectors

    .p2align 4
.Lloop16:
    vmovupd   0(%rax), %ymm4
    vmulpd    0(%r11), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0

    vmovupd  32(%rax), %ymm4
    vmulpd   32(%r11), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm1, %ymm1

    vmovupd  64(%rax), %ymm4
    vmulpd   64(%r11), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm2, %ymm2

    vmovupd  96(%rax), %ymm4
    vmulpd   96(%r11), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm3, %ymm3

    addq    $128, %rax
    addq    $128, %r11
    subq    $16, %r10
    cmpq    $16, %r10
    jae     .Lloop16

.Lcheck_vectors:
    cmpq    $4, %r10
    jb      .Lreduce

    .p2align 4
.Lloop4:
    vmovupd (%rax), %ymm4
    vmulpd  (%r11), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    addq    $32, %rax
    addq    $32, %r11
    subq    $4, %r10
    cmpq    $4, %r10
    jae     .Lloop4

.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    testq   %r10, %r10
    jz      .Lstore

    .p2align 4
.Lscalar:
    vmovsd  (%rax), %xmm4
    vmulsd  (%r11), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    addq    $8, %rax
    addq    $8, %r11
    decq    %r10
    jnz     .Lscalar

.Lstore:
    vmovsd  %xmm0, (%rcx)

    addq    %r8, %rsi               # advance to the next matrix row
    addq    $8, %rcx
    incq    %r9
    cmpq    %rdi, %r9
    jb      .Lrow

    vzeroupper
    ret

    .size   trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
