        .text
        .globl  scal
        .type   scal, @function
        .p2align 4
scal:
        # rdi = n, xmm0 = a, rsi = x
        vbroadcastsd %xmm0, %ymm0     # ymm0 = [a a a a]; low lane still a
        xorl    %ecx, %ecx            # i = 0
        movq    %rdi, %rax
        andq    $-4, %rax             # rax = n & ~3  (end of vector part)

        cmpl    $0, %ecx              # set flags for i vs vector limit
        cmpq    %rax, %rcx
        jae     .Lscalar              # n < 4 -> skip vector loop

        .p2align 4
.Lvector:
        vmovupd (%rsi,%rcx,8), %ymm1  # x[i .. i+3]
        vmulpd  %ymm0, %ymm1, %ymm1  # *= a
        vmovupd %ymm1, (%rsi,%rcx,8)
        addq    $4, %rcx
        cmpq    %rax, %rcx
        jb      .Lvector

        .p2align 4
.Lscalar:
        cmpq    %rdi, %rcx
        jae     .Ldone                # nothing left (n multiple of 4)

        .p2align 4
.Lloop1:
        vmovsd  (%rsi,%rcx,8), %xmm1  # x[i]
        vmulsd  %xmm0, %xmm1, %xmm1  # *= a  (low lane of ymm0 is a)
        vmovsd  %xmm1, (%rsi,%rcx,8)
        addq    $1, %rcx
        cmpq    %rdi, %rcx
        jb      .Lloop1

.Ldone:
        vzeroupper
        ret
        .size   scal, .-scal

        .section .note.GNU-stack,"",@progbits
