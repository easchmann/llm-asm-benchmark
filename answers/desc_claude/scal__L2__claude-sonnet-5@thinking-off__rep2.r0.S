.globl scal
.text
.type scal,@function
scal:
    # rdi = n, xmm0 = a, rsi = x
    testq   %rdi, %rdi
    jle     .Ldone

    vmovddup %xmm0, %xmm0        # broadcast a into low 128 bits
    vinsertf128 $1, %xmm0, %ymm0, %ymm0   # broadcast a into full ymm0 (4 doubles)

    movq    %rdi, %rcx
    andq    $3, %rcx             # remainder for unrolled loop of 4
    movq    %rdi, %rdx
    shrq    $2, %rdx             # number of groups of 4

    xorq    %rax, %rax           # index

    testq   %rdx, %rdx
    jz      .Ltail

.Lmain_loop:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    addq    $4, %rax
    decq    %rdx
    jnz     .Lmain_loop

.Ltail:
    testq   %rcx, %rcx
    jz      .Ldone

.Ltail_loop:
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)
    incq    %rax
    decq    %rcx
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

.size scal,.-scal
