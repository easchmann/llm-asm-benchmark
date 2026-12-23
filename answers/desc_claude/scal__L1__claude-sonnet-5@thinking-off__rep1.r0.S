#include

.globl scal
.type scal,@function

scal:
    # rdi = n, xmm0 = a, rsi = x
    testq   %rdi, %rdi
    jle     .Ldone

    vmovddup %xmm0, %xmm0        # broadcast a into low 128 bits
    vinsertf128 $1, %xmm0, %ymm0, %ymm0  # broadcast a into full ymm (4 copies)

    movq    %rdi, %rcx
    movq    %rsi, %rax           # rax = x pointer

    cmpq    $4, %rcx
    jl      .Ltail_setup

    movq    %rcx, %rdx
    shrq    $2, %rdx             # rdx = n/4
    movq    %rdx, %r8
    shlq    $2, %r8              # r8 = (n/4)*4, number processed in vector loop

.Lvec_loop:
    testq   %rdx, %rdx
    jz      .Lvec_done
    vmovupd (%rax), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    decq    %rdx
    jmp     .Lvec_loop

.Lvec_done:
    subq    %r8, %rcx            # remaining elements

.Ltail_setup:
    vmovapd %xmm0, %xmm0         # xmm0 already has a in low 64 bits (low lane)

.Ltail_loop:
    testq   %rcx, %rcx
    jz      .Ldone
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    decq    %rcx
    jmp     .Ltail_loop

.Ldone:
    vzeroupper
    ret

.size scal,.-scal
