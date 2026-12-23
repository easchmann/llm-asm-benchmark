    .text
    .globl prefix_sum
    .type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out

prefix_sum:
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %eax, %eax              # index i = 0

    cmpq    $4, %rdi
    jb      .Lscalar_head

    # running total vector (broadcast), start at zero
    vpxor   %xmm3, %xmm3, %xmm3     # ymm3 = running total broadcast (zeroed)
    vpxor   %xmm2, %xmm2, %xmm2

    movq    %rdi, %rcx
    andq    $-4, %rcx               # rcx = n rounded down to multiple of 4

    .p2align 4
.Lvec_loop:
    vmovdqu (%rsi,%rax,8), %ymm0    # [a0 a1 a2 a3]

    # stage 1: add lane shifted by 1 (within 256-bit, across 128-bit halves)
    # permute to get [ 0 a0 a1 a2 ]
    vperm2i128 $0x08, %ymm0, %ymm0, %ymm1   # [ 0 0 | a0 a1 ]
    vpalignr $8, %ymm1, %ymm0, %ymm1        # [ a0 a1 | a2 a3 ] aligned-> [0 a0 | a1 a2]
    vpaddq  %ymm1, %ymm0, %ymm0             # [a0, a0+a1, a1+a2, a2+a3]

    # stage 2: add lane shifted by 2
    vperm2i128 $0x08, %ymm0, %ymm0, %ymm1   # low half zero, high half = low half of ymm0
    vpaddq  %ymm1, %ymm0, %ymm0             # full 4-wide inclusive prefix sum

    # add running total
    vpaddq  %ymm3, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx,%rax,8)

    # new running total = last element, broadcast to all lanes
    vpermq  $0xFF, %ymm0, %ymm3

    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvec_loop

    # extract scalar running total
    vmovq   %xmm3, %r8
    vzeroupper
    jmp     .Lscalar_check

.Lscalar_head:
    xorl    %r8d, %r8d              # running total = 0

.Lscalar_check:
    cmpq    %rdi, %rax
    jae     .Ldone

    .p2align 4
.Lscalar_loop:
    addq    (%rsi,%rax,8), %r8
    movq    %r8, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar_loop

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
