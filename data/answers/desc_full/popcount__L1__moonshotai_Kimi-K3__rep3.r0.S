/* popcount.S - count set bits in each 64-bit element */
    .section .rodata
    .p2align 4
.Lmask55:
    .quad 0x5555555555555555, 0x5555555555555555
.Lmask33:
    .quad 0x3333333333333333, 0x3333333333333333
.Lmask0f:
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f

    .text
    .p2align 4
    .globl popcount
    .type popcount, @function
popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    xorl    %ecx, %ecx              # i = 0
    movdqa  .Lmask55(%rip), %xmm3
    movdqa  .Lmask33(%rip), %xmm4
    movdqa  .Lmask0f(%rip), %xmm5
    pxor    %xmm6, %xmm6            # zero for psadbw

.Lloop:
    movq    %rdi, %rax
    subq    %rcx, %rax              # remaining = n - i
    cmpq    $2, %rax
    jl      .Ltail

    movdqu  (%rsi,%rcx,8), %xmm0    # x = a[i .. i+1]

    movdqa  %xmm0, %xmm1
    psrlq   $1, %xmm1
    pand    %xmm3, %xmm1
    psubq   %xmm1, %xmm0            # x -= (x >> 1) & 0x55...

    movdqa  %xmm0, %xmm1
    psrlq   $2, %xmm1
    pand    %xmm4, %xmm1
    pand    %xmm4, %xmm0
    paddq   %xmm1, %xmm0            # nibble counts

    movdqa  %xmm0, %xmm1
    psrlq   $4, %xmm1
    paddq   %xmm1, %xmm0
    pand    %xmm5, %xmm0            # byte counts

    psadbw  %xmm6, %xmm0            # sum bytes in each qword
    movdqu  %xmm0, (%rdx,%rcx,8)    # counts[i .. i+1]

    addq    $2, %rcx
    jmp     .Lloop

.Ltail:
    testq   %rax, %rax
    jle     .Ldone                  # no odd element left

    movq    (%rsi,%rcx,8), %xmm0    # upper qword is zeroed

    movdqa  %xmm0, %xmm1
    psrlq   $1, %xmm1
    pand    %xmm3, %xmm1
    psubq   %xmm1, %xmm0

    movdqa  %xmm0, %xmm1
    psrlq   $2, %xmm1
    pand    %xmm4, %xmm1
    pand    %xmm4, %xmm0
    paddq   %xmm1, %xmm0

    movdqa  %xmm0, %xmm1
    psrlq   $4, %xmm1
    paddq   %xmm1, %xmm0
    pand    %xmm5, %xmm0

    psadbw  %xmm6, %xmm0
    movq    %xmm0, (%rdx,%rcx,8)

.Ldone:
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
