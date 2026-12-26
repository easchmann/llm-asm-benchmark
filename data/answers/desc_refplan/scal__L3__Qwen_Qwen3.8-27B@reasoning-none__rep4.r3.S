    .text
    .globl scal
    .type scal, @function

scal:
    # n in rdi, x in rsi, a in xmm0
    # Multiply each element of x by a, in place.

    # rax = n & ~3 (largest multiple of 4 <= n)
    movq    rax, rdi
    andq    rax, -4

    # Broadcast a to ymm0 (low 64 bits contain a, duplicated to all 4 lanes)
    vmovddup ymm0, xmm0

    # Use rbx as pointer into x
    movq    rbx, rsi

    # Number of vector iterations = rax / 4
    movq    rcx, rax
    shrq    rcx, 2

    # If rcx == 0, skip vector loop
    testq   rcx, rcx
    jz      .Lscalar_start

.Lvector_loop:
    # Load 4 doubles from x + 32*i (4 * 8 = 32 bytes per iteration)
    vmovapd ymm1, [rbx]
    vmulpd  ymm1, ymm1, ymm0
    vmovapd [rbx], ymm1
    addq    rbx, 32
    decq    rcx
    jnz     .Lvector_loop

.Lscalar_start:
    # Remaining elements = n - (n & ~3)
    movq    rcx, rdi
    subq    rcx, rax

    # If no remaining elements, done
    testq   rcx, rcx
    jz      .Ldone

.Lscalar_loop:
    movsd   xmm1, [rbx]
    mulsd   xmm1, xmm0
    movsd   [rbx], xmm1
    addq    rbx, 8
    decq    rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
