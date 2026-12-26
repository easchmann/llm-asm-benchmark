    .text
.globl scal
.type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    movq    %rdi, %rcx          # rcx = n
    movq    %rcx, %rdx
    shrq    $2, %rdx            # rdx = n / 4 (vector count)

    vbroadcastsd %xmm0, %ymm0   # ymm0 = {a, a, a, a}

    xor     %eax, %eax          # i = 0
    testq   %rdx, %rdx
    jz      .Lscalar_start      # if no vector iterations

.Lvector:
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    addq    $4, %rax
    decq    %rdx
    jnz     .Lvector

.Lscalar_start:
    subq    %rax, %rcx          # rcx = remaining elements (n % 4)
    testq   %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    movsd   (%rsi,%rax,8), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi,%rax,8)
    incq    %rax
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size scal, .-scal
