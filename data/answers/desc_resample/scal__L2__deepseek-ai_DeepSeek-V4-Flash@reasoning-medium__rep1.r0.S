/* scal function: x = a * x, vector length n */
.text
.globl scal
.type scal, @function

scal:
    # rdi = n, xmm0 = a, rsi = x
    test %rdi, %rdi
    jz   .L_done            # if n == 0, return

    # Broadcast scalar a into all lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    mov  %rdi, %rax         # rax = n (remaining elements)
    # Loop processing 4 doubles at a time
.L_loop4:
    cmp  $4, %rax
    jl   .L_loop_scalar
    vmovupd (%rsi), %ymm2    # load 4 doubles
    vmulpd %ymm1, %ymm2, %ymm2  # multiply by a
    vmovupd %ymm2, (%rsi)    # store back
    add  $32, %rsi           # advance pointer by 4*8 bytes
    sub  $4, %rax
    jmp  .L_loop4

.L_loop_scalar:
    test %rax, %rax
    jz   .L_done
    vmovsd (%rsi), %xmm2     # load one double
    vmulsd %xmm0, %xmm2, %xmm2   # multiply by a
    vmovsd %xmm2, (%rsi)     # store back
    add  $8, %rsi
    dec  %rax
    jmp  .L_loop_scalar

.L_done:
    vzeroupper               # clear upper YMM state
    ret

.size scal, .-scal
