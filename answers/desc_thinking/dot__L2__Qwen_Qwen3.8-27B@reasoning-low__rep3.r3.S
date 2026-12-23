.globl dot
.type dot, @function

dot:
    mov %rdi, %r8          # r8 = n
    and $3, %r8            # r8 = n % 4 (tail count)
    shr $2, %rdi           # rdi = n / 4 (main loop count)

    vpxor %ymm0, %ymm0, %ymm0

    test %rdi, %rdi
    jz .Lskip_main

.Lmain_loop:
    vmovupd 0(%rsi), %ymm1
    vmulpd 0(%rdx), %ymm1, %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    addq $32, %rsi
    addq $32, %rdx
    decq %rdi
    jnz .Lmain_loop

.Lskip_main:
    # Reduce ymm0 = [a, b, c, d] to xmm0 = [a+c, b+d]
    # Must extract $1 FIRST to avoid clobbering ymm0's upper half
    vextractf128 $1, %ymm0, %xmm1   # xmm1 = [c, d]
    vextractf128 $0, %ymm0, %xmm0   # xmm0 = [a, b]
    vaddpd %xmm1, %xmm0, %xmm0      # xmm0 = [a+c, b+d]

    # Handle tail (scalar)
    test %r8, %r8
    jz .Lfinalize

.Ltail_loop:
    movsd 0(%rdx), %xmm1
    mulsd 0(%rsi), %xmm1
    addsd %xmm1, %xmm0
    addq $8, %rsi
    addq $8, %rdx
    decq %r8
    jnz .Ltail_loop

.Lfinalize:
    # Horizontal sum: xmm0 = [lo, hi] -> lo + hi
    movhlps %xmm0, %xmm1
    addsd %xmm1, %xmm0

    vzeroupper
    ret

.size dot, .-dot
