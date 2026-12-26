    .text
    .globl prefix_sum
    .type prefix_sum, @function
# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
prefix_sum:
    xorl    %eax, %eax              # s = 0
    xorl    %ecx, %ecx              # i = 0

    cmpq    $4, %rdi
    jl      .Ltail

    movq    %rdi, %r8
    andq    $-4, %r8                # count handled by vector loop
    vpxor   %xmm3, %xmm3, %xmm3     # ymm3 = 0

.Lvec:
    vmovdqu (%rsi,%rcx,8), %ymm0            # [x0,x1,x2,x3]

    vpermq  $0x90, %ymm0, %ymm1             # [x0,x0,x1,x2]
    vpblendd $0x03, %ymm3, %ymm1, %ymm1     # [ 0,x0,x1,x2]
    vpaddq  %ymm1, %ymm0, %ymm0             # [x0, x0+x1, x1+x2, x2+x3]

    vpermq  $0x40, %ymm0, %ymm1             # [y0,y0,y0,y1]
    vpblendd $0x0F, %ymm3, %ymm1, %ymm1     # [ 0, 0,y0,y1]
    vpaddq  %ymm1, %ymm0, %ymm0             # prefix sums of the 4 elements

    vmovq   %rax, %xmm2
    vpbroadcastq %xmm2, %ymm2
    vpaddq  %ymm2, %ymm0, %ymm0             # add running total

    vmovdqu %ymm0, (%rdx,%rcx,8)

    vextracti128 $1, %ymm0, %xmm2
    vpextrq $1, %xmm2, %rax                 # s = last element

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvec

    vzeroupper

.Ltail:
    cmpq    %rdi, %rcx
    jge     .Ldone
.Ltailloop:
    addq    (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Ltailloop

.Ldone:
    ret
    .size prefix_sum, .-prefix_sum
    .section .note.GNU-stack,"",@progbits
