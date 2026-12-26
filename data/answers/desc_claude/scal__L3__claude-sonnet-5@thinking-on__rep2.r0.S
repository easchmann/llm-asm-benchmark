.globl scal
.text
.p2align 4
scal:
    testq   %rdi, %rdi
    jle     .Ldone

    vbroadcastsd %xmm0, %ymm1   # broadcast a to all 4 lanes

    movq    %rdi, %rax
    shrq    $2, %rax            # number of 4-element chunks
    xorq    %rcx, %rcx          # index

.Lvec_loop:
    testq   %rax, %rax
    jz      .Lrem_loop
    vmovupd (%rsi,%rcx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq    $4, %rcx
    decq    %rax
    jmp     .Lvec_loop

.Lrem_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone
    vmovsd  (%rsi,%rcx,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rcx,8)
    incq    %rcx
    jmp     .Lrem_loop

.Ldone:
    vzeroupper
    ret
