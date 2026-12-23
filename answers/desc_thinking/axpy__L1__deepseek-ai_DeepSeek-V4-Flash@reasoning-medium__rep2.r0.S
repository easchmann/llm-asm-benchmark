.file "axpy.s"
.text
.globl axpy
.type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    vbroadcastsd %xmm0, %ymm1        # ymm1 = [a, a, a, a]
    mov %rdi, %rcx                   # rcx = n
    mov %rdi, %rax                   # rax = n
    and $3, %rax                     # remainder = n % 4
    shr $2, %rcx                     # full vector count = n / 4

    test %rcx, %rcx
    jz .Ltail                        # if no full vectors, go to tail

.Lloop:                              # process 4 doubles per iteration
    vmovupd (%rsi), %ymm2            # x[i..i+3]
    vmovupd (%rdx), %ymm3            # y[i..i+3]
    vmulpd %ymm1, %ymm2, %ymm2       # ymm2 = a * x
    vaddpd %ymm3, %ymm2, %ymm2       # ymm2 = a*x + y
    vmovupd %ymm2, (%rdx)            # store back to y
    add $32, %rsi                    # advance x by 4 doubles
    add $32, %rdx                    # advance y by 4 doubles
    dec %rcx
    jnz .Lloop

.Ltail:
    test %rax, %rax                  # any remaining elements?
    jz .Ldone

.Ltail_loop:                         # scalar tail, handles 0-3 remaining elements
    movsd (%rsi), %xmm2
    mulsd %xmm1, %xmm2               # xmm2 = a * x[i]
    addsd (%rdx), %xmm2              # xmm2 = a*x + y[i]
    movsd %xmm2, (%rdx)
    add $8, %rsi
    add $8, %rdx
    dec %rax
    jnz .Ltail_loop

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy
