    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
prefix_sum:
    vpxor   %ymm0, %ymm0, %ymm0          # running carry (broadcast in all lanes)
    vpxor   %ymm5, %ymm5, %ymm5          # zero
    xorl    %eax, %eax                   # i = 0
    movq    %rdi, %rcx
    andq    $-4, %rcx                    # vector-processable count
    jz      .Ltail

    .p2align 4
.Lloop:
    vmovdqu (%rsi,%rax,8), %ymm1         # [a0,a1,a2,a3]

    # shift by one element: [0,a0,a1,a2]
    vpermq  $0x90, %ymm1, %ymm2          # [a0,a0,a1,a2]
    vpblendd $0x03, %ymm5, %ymm2, %ymm2  # lane0 = 0
    vpaddq  %ymm2, %ymm1, %ymm1          # [a0,a0+a1,a1+a2,a2+a3]

    # shift by two elements: [0,0,x0,x1]
    vpermq  $0x40, %ymm1, %ymm2          # [x0,x0,x0,x1]
    vpblendd $0x0F, %ymm5, %ymm2, %ymm2  # lanes0,1 = 0
    vpaddq  %ymm2, %ymm1, %ymm1          # in-block prefix sums

    vpaddq  %ymm0, %ymm1, %ymm1          # add carry
    vmovdqu %ymm1, (%rdx,%rax,8)
    vpermq  $0xFF, %ymm1, %ymm0          # new carry = last element broadcast

    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lloop

.Ltail:
    vmovq   %xmm0, %r8                   # scalar running sum
    cmpq    %rdi, %rax
    jae     .Ldone

.Lscalar:
    addq    (%rsi,%rax,8), %r8
    movq    %r8, (%rdx,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar

.Ldone:
    vzeroupper
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
