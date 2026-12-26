    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Arguments: rdi = n, xmm0 = a, rsi = x, rdx = y

    # Save 'a' in xmm7 as a scalar for the tail loop
    vmovddup %xmm0, %xmm7          # xmm7 = [a, a]

    # Broadcast 'a' across all 4 lanes for the vector loop
    vbroadcastsd %xmm0, %ymm0      # ymm0 = [a, a, a, a]

    mov     %rdi, %rcx
    shr     $2, %rcx                # rcx = n / 4
    jz      .Ltail

.Lvec:
    vmovupd (%rsi), %ymm1          # load 4 doubles from x
    vmovupd (%rdx), %ymm2          # load 4 doubles from y
    vmulpd  %ymm0, %ymm1, %ymm1    # ymm1 = a * x
    vaddpd  %ymm2, %ymm1, %ymm3    # ymm3 = a*x + y
    vmovupd %ymm3, (%rdx)          # store result to y
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvec

.Ltail:
    mov     %rdi, %rcx
    and     $3, %rcx                # rcx = n % 4
    jz      .Ldone

.Lscalar:
    movsd   (%rsi), %xmm1          # load x[i]
    movsd   (%rdx), %xmm2          # load y[i]
    mulsd   %xmm7, %xmm1           # xmm1 = a * x[i]
    addsd   %xmm2, %xmm1           # xmm1 = a*x[i] + y[i]
    movsd   %xmm1, (%rdx)          # store y[i]
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Lscalar

.Ldone:
    vzeroupper
    ret
    .size axpy, .-axpy
