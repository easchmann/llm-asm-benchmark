.text
.globl axpy
.type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    vbroadcastsd %xmm0, %ymm1     # ymm1 = {a, a, a, a}

    mov %rdi, %rcx                # rcx = n
    shr $2, %rcx                  # rcx = n / 4 (floor)
    je .Ltail                     # if n < 4, jump to tail

.Lloop:
    vmovupd (%rsi), %ymm2         # load 4 x values
    vmovupd (%rdx), %ymm3         # load 4 y values
    vmulpd %ymm1, %ymm2, %ymm2    # ymm2 = a * x
    vaddpd %ymm2, %ymm3, %ymm3    # ymm3 = a*x + y
    vmovupd %ymm3, (%rdx)         # store 4 y values
    add $32, %rsi                 # advance x by 4 doubles
    add $32, %rdx                 # advance y by 4 doubles
    dec %rcx
    jnz .Lloop

.Ltail:
    mov %rdi, %rcx
    and $3, %rcx                  # remainder = n % 4
    jz .Ldone

.Lscalar:
    movsd (%rsi), %xmm2           # load x[i]
    mulsd %xmm0, %xmm2            # xmm2 = a * x[i]
    movsd (%rdx), %xmm3           # load y[i]
    addsd %xmm2, %xmm3            # y[i] = a*x[i] + y[i]
    movsd %xmm3, (%rdx)           # store back
    add $8, %rsi                  # advance x by 1 double
    add $8, %rdx                  # advance y by 1 double
    dec %rcx
    jnz .Lscalar

.Ldone:
    ret
.size axpy, .-axpy
