.globl scal
.text
scal:
    # rdi = n, xmm0 = a, rsi = x
    testq   %rdi, %rdi
    jle     .Ldone

    vmovddup %xmm0, %xmm0        # broadcast a into both lanes of xmm0
    vinsertf128 $1, %xmm0, %ymm0, %ymm0  # broadcast into ymm0 (4 doubles)

    movq    %rdi, %rcx
    movq    %rsi, %rax           # rax = x pointer, working copy

    # process in chunks of 4 doubles with AVX
    movq    %rcx, %rdx
    shrq    $2, %rdx             # rdx = n / 4
    testq   %rdx, %rdx
    je      .Ltail_setup

.Lloop4:
    vmovupd (%rax), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rax)
    addq    $32, %rax
    decq    %rdx
    jne     .Lloop4

.Ltail_setup:
    andq    $3, %rcx             # remaining elements (n % 4)
    testq   %rcx, %rcx
    je      .Lend

    vmovsd  %xmm0, %xmm0, %xmm0  # scalar a is already in low lane

.Ltail_loop:
    vmovsd  (%rax), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rax)
    addq    $8, %rax
    decq    %rcx
    jne     .Ltail_loop

.Lend:
    vzeroupper
.Ldone:
    ret
