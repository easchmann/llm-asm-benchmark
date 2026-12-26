.section .text
.globl axpy
.type axpy, @function
axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    mov %rdi, %rcx          # copy n to rcx
    shr $2, %rcx            # rcx = n / 4 (number of 4-double chunks)
    test %rcx, %rcx
    jz 1f                   # if zero, jump to remainder

    vbroadcastsd %xmm0, %ymm0   # broadcast a to all 4 lanes of ymm0

2:  # vector loop
    vmovupd (%rsi), %ymm1       # load 4 doubles from x
    vmovupd (%rdx), %ymm2       # load 4 doubles from y
    vmulpd %ymm1, %ymm0, %ymm3  # ymm3 = a * x
    vaddpd %ymm2, %ymm3, %ymm3  # ymm3 = a*x + y
    vmovupd %ymm3, (%rdx)       # store 4 doubles to y
    add $32, %rsi               # advance x by 4*8=32 bytes
    add $32, %rdx               # advance y by 32 bytes
    dec %rcx
    jnz 2b

1:  # remainder loop
    mov %rdi, %rcx
    and $3, %rcx                # rcx = n % 4
    jz 3f                       # if zero, done

4:  # scalar loop
    movsd (%rsi), %xmm1         # load x[i]
    mulsd %xmm0, %xmm1          # xmm1 = a * x[i]
    addsd (%rdx), %xmm1         # xmm1 += y[i]
    movsd %xmm1, (%rdx)         # store y[i]
    add $8, %rsi
    add $8, %rdx
    dec %rcx
    jnz 4b

3:
    vzeroupper                  # clear upper bits of ymm registers
    ret
.size axpy, .-axpy
