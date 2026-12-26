.globl axpy
.type axpy, @function
axpy:
    # Broadcast scalar 'a' from XMM0 to all lanes of YMM0
    vbroadcastsd %xmm0, %ymm0

    # Compute vector loop count: n / 4
    mov %rdi, %rcx
    shr $2, %rcx           # rcx = n >> 2 (n / 4)
    test %rcx, %rcx
    jz .Lremainder         # if n < 4, skip vector loop

.Lvector_loop:
    vmovupd (%rsi), %ymm1      # load 4 doubles from x
    vmulpd %ymm0, %ymm1, %ymm1 # ymm1 = a * x
    vaddpd (%rdx), %ymm1, %ymm1 # ymm1 += y
    vmovupd %ymm1, (%rdx)      # store result to y
    add $32, %rsi              # advance x by 4*8 bytes
    add $32, %rdx              # advance y by 4*8 bytes
    dec %rcx
    jnz .Lvector_loop

.Lremainder:
    # Compute remainder: n % 4
    and $3, %rdi
    test %rdi, %rdi
    jz .Ldone

.Lscalar_loop:
    vmovsd (%rsi), %xmm1       # load 1 double from x
    vmulsd %xmm0, %xmm1, %xmm1 # xmm1 = a * x (xmm0 still holds a)
    vaddsd (%rdx), %xmm1, %xmm1 # xmm1 += y
    vmovsd %xmm1, (%rdx)       # store result to y
    add $8, %rsi               # advance x by 8 bytes
    add $8, %rdx               # advance y by 8 bytes
    dec %rdi
    jnz .Lscalar_loop

.Ldone:
    ret
