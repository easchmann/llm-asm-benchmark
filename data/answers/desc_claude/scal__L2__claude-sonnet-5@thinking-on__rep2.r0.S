        .text
        .globl scal
        .type scal,@function

scal:
        # rdi = n, xmm0 = a, rsi = x
        vbroadcastsd %xmm0, %ymm0      # broadcast a into all 4 lanes

        movq    %rdi, %r8              # r8 = n (save)
        xorq    %rax, %rax             # rax = current index

        movq    %r8, %r9
        shrq    $2, %r9                # r9 = n / 4
        testq   %r9, %r9
        jz      .Lremainder

.Lloop4:
        vmovupd (%rsi,%rax,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd %ymm1, (%rsi,%rax,8)
        addq    $4, %rax
        decq    %r9
        jnz     .Lloop4

.Lremainder:
        cmpq    %r8, %rax
        jge     .Ldone

.Lloop1:
        vmovsd  (%rsi,%rax,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rsi,%rax,8)
        incq    %rax
        cmpq    %r8, %rax
        jl      .Lloop1

.Ldone:
        vzeroupper
        ret

        .size scal,.-scal
