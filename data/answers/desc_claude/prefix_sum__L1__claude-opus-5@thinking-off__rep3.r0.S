    .text
    .globl prefix_sum
    .type prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out

prefix_sum:
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %eax, %eax              # running sum s = 0
    xorl    %ecx, %ecx              # i = 0

    # Need at least 4 elements to use the vector path
    cmpq    $4, %rdi
    jl      .Lscalar

    movq    %rdi, %r8
    andq    $-4, %r8                # r8 = n rounded down to multiple of 4

    vpxor   %xmm3, %xmm3, %xmm3     # zero for broadcasting the carry

.Lvec_loop:
    vmovdqu (%rsi,%rcx,8), %ymm0    # [a0 a1 a2 a3]

    # shift lanes up by one 64-bit element: [0 a0 a1 a2]
    vpermq  $0x90, %ymm0, %ymm1     # [a0 a0 a1 a2]
    vpblendd $0x03, %ymm3, %ymm1, %ymm1   # zero lowest qword -> [0 a0 a1 a2]
    vpaddq  %ymm1, %ymm0, %ymm0     # [a0, a0+a1, a1+a2, a2+a3]

    # shift lanes up by two 64-bit elements: [0 0 b0 b1]
    vpermq  $0x40, %ymm0, %ymm1     # [b0 b1 b0 b1] -> lanes: 0,1,0,1
    vpblendd $0x0F, %ymm3, %ymm1, %ymm1   # zero low 128 bits -> [0 0 b0 b1]
    vpaddq  %ymm1, %ymm0, %ymm0     # full 4-element prefix sum

    # add carry-in (running sum) broadcast to all lanes
    vmovq   %rax, %xmm2
    vpbroadcastq %xmm2, %ymm2
    vpaddq  %ymm2, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx,%rcx,8)

    # new running sum = highest lane
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $1, %xmm1, %rax

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvec_loop

    vzeroupper

.Lscalar:
    cmpq    %rdi, %rcx
    jae     .Ldone
.Ltail:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Ltail

.Ldone:
    ret

    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
