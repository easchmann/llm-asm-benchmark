.globl scal
.type scal, @function

scal:
    # rdi = n, xmm0 = a, rsi = x
    vbroadcastsd %xmm0, %ymm0

    xorq    %rax, %rax        # index = 0
    movq    %rdi, %r9
    andq    $-4, %r9          # r9 = n rounded down to multiple of 4

.main_loop:
    cmpq    %r9, %rax
    jge     .tail_loop
    vmovupd (%rsi,%rax,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi,%rax,8)
    addq    $4, %rax
    jmp     .main_loop

.tail_loop:
    cmpq    %rdi, %rax
    jge     .done
    vmovsd  (%rsi,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi,%rax,8)
    incq    %rax
    jmp     .tail_loop

.done:
    vzeroupper
    ret

.size scal, .-scal
