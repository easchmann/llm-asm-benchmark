    .text
    .globl scal
scal:
    # n in %rdi, a in %xmm0, x in %rdx
    movq    %rdi, %rcx          # rcx = n
    shrq    $2, %rcx            # rcx = n/4 (full 4‑element blocks)
    movq    %rdi, %r8           # r8 = n
    andq    $3, %r8             # r8 = n%4 (remaining elements)

    # Broadcast scalar a to all lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    testq   %rcx, %rcx
    jz      .Lremainder

.Lblock_loop:
    vmovupd (%rdx), %ymm2       # load 4 doubles
    vmulpd  %ymm2, %ymm1, %ymm2 # multiply by scalar a
    vmovupd %ymm2, (%rdx)       # store back
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lblock_loop

.Lremainder:
    testq   %r8, %r8
    jz      .Ldone

.Lscalar_loop:
    vmovsd  (%rdx), %xmm2       # load one double
    vmulsd  %xmm2, %xmm0, %xmm2 # multiply by scalar a
    vmovsd  %xmm2, (%rdx)       # store back
    addq    $8, %rdx
    decq    %r8
    jnz     .Lscalar_loop

.Ldone:
    vzeroupper                  # clear upper YMM state
    ret
