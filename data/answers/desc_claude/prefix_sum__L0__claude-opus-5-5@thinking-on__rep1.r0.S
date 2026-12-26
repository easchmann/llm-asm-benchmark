    .text
    .globl prefix_sum
    .type prefix_sum, @function
# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
prefix_sum:
    xorl    %eax, %eax              # i = 0
    vpxor   %xmm3, %xmm3, %xmm3     # running carry broadcast (all 4 lanes)
    movq    %rdi, %rcx
    andq    $-4, %rcx               # n rounded down to multiple of 4
    jz      .Ltail_setup

.Lvec_loop:
    vmovdqu     (%rsi,%rax,8), %ymm0          # [a0 a1 a2 a3]
    vpslldq     $8, %ymm0, %ymm1              # [0 a0 0 a2]
    vpaddq      %ymm1, %ymm0, %ymm0           # [a0 a01 a2 a23]
    vperm2i128  $0x08, %ymm0, %ymm0, %ymm1    # [0 0 a0 a01]
    vpshufd     $0xEE, %ymm1, %ymm1           # [0 0 a01 a01]
    vpaddq      %ymm1, %ymm0, %ymm0           # [a0 a01 a012 a0123]
    vpaddq      %ymm3, %ymm0, %ymm0           # + carry
    vmovdqu     %ymm0, (%rdx,%rax,8)
    vpermq      $0xFF, %ymm0, %ymm3           # broadcast last element
    addq        $4, %rax
    cmpq        %rcx, %rax
    jb          .Lvec_loop

.Ltail_setup:
    vmovq   %xmm3, %r8              # s = carry
    cmpq    %rdi, %rax
    jae     .Ldone

.Ltail_loop:
    addq    (%rsi,%rax,8), %r8
    movq    %r8, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
