    .globl dot
    .type dot, @function

dot:
    # rdi = n, rsi = x, rdx = y
    # Returns result in xmm0

    mov     r10, rdi          # r10 = n (save)
    and     r11, rdi, 3       # r11 = n mod 4
    shr     rdi, 2            # rdi = n / 4 (main loop iterations)

    vxorpd  ymm0, ymm0, ymm0  # accumulator = 0

    # Main loop: process 4 doubles per iteration
.Lmain_loop:
    vmulpd  ymm1, ymmword [rsi], ymmword [rdx]
    vaddpd  ymm0, ymm0, ymm1
    add     rsi, 32
    add     rdx, 32
    dec     rdi
    jnz     .Lmain_loop

    # Tail loop: process remaining 1-3 elements scalarly
.Ltail_loop:
    movsd   xmm1, [rsi]
    movsd   xmm2, [rdx]
    vmulsd  xmm1, xmm1, xmm2
    addsd   xmm0, xmm0, xmm1
    add     rsi, 8
    add     rdx, 8
    dec     r11
    jnz     .Ltail_loop

    # Horizontal sum of 4 lanes in ymm0
    vextractf128  xmm1, ymm0, 1   # xmm1 = [s2, s3]
    vaddpd        xmm0, xmm0, xmm1 # xmm0 = [s0+s2, s1+s3]
    unpckhpd      xmm1, xmm0, xmm0 # xmm1 = [s1+s3, s1+s3]
    addsd         xmm0, xmm0, xmm1 # xmm0 = [(s0+s2)+(s1+s3), ...]

    ret

    .size dot, . - dot
