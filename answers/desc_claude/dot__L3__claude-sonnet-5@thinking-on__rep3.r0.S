.text
.globl dot
.type dot,@function
dot:
    # rdi = n, rsi = x, rdx = y
    xor     %rcx, %rcx          # rcx = index
    vxorpd  %ymm0, %ymm0, %ymm0 # accumulator (4 doubles)

    mov     %rdi, %r8
    and     $-4, %r8            # r8 = largest multiple of 4 <= n

.loop4:
    cmp     %r8, %rcx
    jge     .reduce

    vmovupd (%rsi,%rcx,8), %ymm1
    vmovupd (%rdx,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    add     $4, %rcx
    jmp     .loop4

.reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0[0] = sum of the 4 lanes

.scalar_loop:
    cmp     %rdi, %rcx
    jge     .done

    vmovsd  (%rsi,%rcx,8), %xmm1
    vmovsd  (%rdx,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    inc     %rcx
    jmp     .scalar_loop

.done:
    vzeroupper
    ret

.size dot, .-dot
