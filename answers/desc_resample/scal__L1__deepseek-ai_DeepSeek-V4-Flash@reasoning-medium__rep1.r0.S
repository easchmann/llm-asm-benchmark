    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, rsi = x, xmm0 = a
    test %rdi, %rdi
    jle .L_done

    vbroadcastsd %xmm0, %ymm2       # broadcast a to all 4 lanes

.L_loop4:
    cmp $4, %rdi
    jl .L_tail
    vmovupd (%rsi), %ymm3           # load 4 doubles
    vmulpd %ymm2, %ymm3, %ymm3      # multiply by a
    vmovupd %ymm3, (%rsi)           # store back
    sub $4, %rdi
    add $32, %rsi
    jmp .L_loop4

.L_tail:
    test %rdi, %rdi
    jz .L_done
.L_scalar:
    vmovsd (%rsi), %xmm1            # load 1 double
    vmulsd %xmm0, %xmm1, %xmm1      # multiply by a
    vmovsd %xmm1, (%rsi)            # store back
    dec %rdi
    add $8, %rsi
    jnz .L_scalar

.L_done:
    vzeroupper
    ret
    .size scal, .-scal
