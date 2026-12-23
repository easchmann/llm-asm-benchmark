.section .rodata
.align 32
mask_high:
    .quad 0, 0, -1, -1

.text
.globl prefix_sum
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # r10 = n rounded down to multiple of 4
    movq    %rdi, %r10
    andq    $-4, %r10
    testq   %r10, %r10
    je      .Lscalar

    # running total in r8, initially 0
    xorl    %r8d, %r8d
    xorl    %ecx, %ecx           # i = 0

.Lloop4:
    # load 4 longs from a[i]
    vmovdqu (%rsi,%rcx,8), %ymm0

    # block prefix within 4 elements
    vpsrldq $8, %ymm0, %ymm1          # [0, a0, 0, a2] (per 128-bit lane)
    vpaddq  %ymm0, %ymm1, %ymm1      # [a0, a0+a1, a2, a2+a3]

    # broadcast element 1 (a0+a1) to all, mask to last two positions
    vpermq  $0x55, %ymm1, %ymm2       # [a0+a1, a0+a1, a0+a1, a0+a1]
    vmovdqa mask_high(%rip), %ymm3
    vpand   %ymm3, %ymm2, %ymm2       # [0,0,a0+a1,a0+a1]
    vpaddq  %ymm1, %ymm2, %ymm1       # [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    # add previous running total to all elements and store
    vpbroadcastq %r8, %ymm2
    vpaddq  %ymm1, %ymm2, %ymm3
    vmovdqu %ymm3, (%rdx,%rcx,8)

    # extract block total (last element of prefix) and update running total
    vextracti128 $1, %ymm1, %xmm4     # high 128 bits → [a0+a1+a2, a0+a1+a2+a3]
    vpextrq $1, %xmm4, %r9
    addq    %r9, %r8

    addq    $4, %rcx
    cmpq    %r10, %rcx
    jl      .Lloop4

.Lscalar:
    # remainder (n % 4) elements
    cmpq    %rdi, %rcx
    jge     .Ldone
.Lloop_scalar:
    movq    (%rsi,%rcx,8), %rax
    addq    %r8, %rax               # new prefix sum
    movq    %rax, (%rdx,%rcx,8)
    movq    %rax, %r8               # update running total
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lloop_scalar

.Ldone:
    vzeroupper
    ret
    .size   prefix_sum, .-prefix_sum
