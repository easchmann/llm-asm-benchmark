/* scal: x[i] = a * x[i] for i = 0..n-1 */
    .text
    .globl scal
    .type scal, @function
scal:
    # n in %rdi, a in %xmm0, x in %rdx
    movq    %rdx, %rax          # pointer to array
    # Number of 4-element blocks
    movq    %rdi, %rcx
    shrq    $2, %rcx            # rcx = n / 4
    # Broadcast a to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0    # ymm0 = [a, a, a, a]

    testq   %rcx, %rcx
    je      .Lremainder

.Lvector:
    vmovupd (%rax), %ymm1       # load 4 doubles
    vmulpd  %ymm0, %ymm1, %ymm1 # multiply by a
    vmovupd %ymm1, (%rax)       # store result
    addq    $32, %rax           # advance 4 doubles
    decq    %rcx
    jnz     .Lvector

.Lremainder:
    movq    %rdi, %rcx
    andq    $3, %rcx            # remainder = n % 4
    testq   %rcx, %rcx
    je      .Ldone
.Lscalar:
    movsd   (%rax), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lscalar

.Ldone:
    vzeroupper
    ret
    .size scal, .-scal
