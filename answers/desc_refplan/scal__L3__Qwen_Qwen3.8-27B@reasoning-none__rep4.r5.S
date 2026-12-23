    .text
    .globl scal
    .type scal, @function

scal:
    # n in rdi, x in rsi, a in xmm0
    # Multiply each element of x by a, in place.

    # rax = n & ~3 (largest multiple of 4 <= n)
    mov     rax, rdi
    and     rax, -4

    # Broadcast a to ymm0 (low 64 bits contain a, duplicated to all 4 lanes)
    vmovddup ymm0, xmm0

    # Use rbx as pointer into x
    mov     rbx, rsi

    # Number of vector iterations = rax / 4
    mov     rcx, rax
    shr     rcx, 2

    # If rcx == 0, skip vector loop
    test    rcx, rcx
    jz      .Lscalar_start

.Lvector_loop:
    # Load 4 doubles from x + 32*i (4 * 8 = 32 bytes per iteration)
    vmovupd ymm1, (rbx)
    vmulpd  ymm1, ymm1, ymm0
    vmovupd (rbx), ymm1
    add     rbx, 32
    dec     rcx
    jnz     .Lvector_loop

.Lscalar_start:
    # Remaining elements = n - (n & ~3)
    mov     rcx, rdi
    sub     rcx, rax

    # If no remaining elements, done
    test    rcx, rcx
    jz      .Ldone

.Lscalar_loop:
    movsd   xmm1, (rbx)
    mulsd   xmm1, xmm0
    movsd   (rbx), xmm1
    add     rbx, 8
    dec     rcx
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
