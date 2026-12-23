    .text
    .globl trmv
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xor     %r8, %r8            # i = 0

row_loop:
    cmp     %rdi, %r8
    jae     done

    lea     (%r8), %r10
    inc     %r10                # r10 = i+1
    mov     %r10, %r11
    and     $-4, %r11           # r11 = (i+1) & ~3

    vxorpd  %ymm0, %ymm0, %ymm0 # sum = 0.0

    xor     %r9, %r9            # j = 0

vector_loop:
    cmp     %r11, %r9
    jae     reduce

    vmovupd (%rsi,%r9,8), %ymm1      # L[i][j..j+3]
    vmulpd  (%rdx,%r9,8), %ymm1, %ymm1  # * x[j..j+3]
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %r9
    jmp     vector_loop

reduce:
    # horizontal sum of ymm0 (4 doubles)
    vperm2f128 $0x01, %ymm0, %ymm0, %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    vhaddpd %ymm0, %ymm0, %ymm0
    vmovsd  %xmm0, %xmm0, %xmm1   # copy low double
    vmovsd  %xmm1, -8(%rsp)       # (safe use stack: 8 bytes)
    movsd   -8(%rsp), %xmm0
    # now xmm0[0] = sum of vector part

    # scalar tail:
scalar_loop:
    cmp     %r8, %r9
    ja      store_result

    movsd   (%rsi,%r9,8), %xmm1
    mulsd   (%rdx,%r9,8), %xmm1
    addsd   %xmm1, %xmm0
    inc     %r9
    jmp     scalar_loop

store_result:
    movsd   %xmm0, (%rcx,%r8,8)   # y[i] = sum

    # advance row pointer: rsi += n*8
    lea     (%rsi,%rdi,8), %rsi
    inc     %r8
    jmp     row_loop

done:
    vzeroupper
    ret
