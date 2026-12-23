.globl dot
.type dot,@function

dot:
    # rdi = n, rsi = x, rdx = y
    xorpd   %xmm0, %xmm0        # scalar accumulator
    vxorpd  %ymm1, %ymm1, %ymm1 # vector accumulator
    xor     %rax, %rax          # index i = 0

    mov     %rdi, %r8
    and     $-4, %r8            # r8 = largest multiple of 4 <= n

.vec_loop:
    cmp     %r8, %rax
    jge     .vec_done
    vmovupd (%rsi,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    add     $4, %rax
    jmp     .vec_loop

.vec_done:
    # horizontal-reduce ymm1 (4 doubles) into a single scalar
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1   # xmm1 = [a0+a2, a1+a3]
    vhaddpd %xmm1, %xmm1, %xmm1   # xmm1[0] = a0+a1+a2+a3
    vaddsd  %xmm1, %xmm0, %xmm0

.scalar_loop:
    cmp     %rdi, %rax
    jge     .done
    movsd   (%rsi,%rax,8), %xmm2
    mulsd   (%rdx,%rax,8), %xmm2
    addsd   %xmm2, %xmm0
    inc     %rax
    jmp     .scalar_loop

.done:
    vzeroupper
    ret

.size dot, .-dot
