.section .text
.globl axpy
.type axpy, @function
axpy:
    # Broadcast scalar 'a' (in XMM0) to all four lanes of YMM0
    vbroadcastsd ymm0, xmm0

    # Compute vector loop count (n / 4) and remainder (n % 4)
    mov rcx, rdi          # rcx = n
    shr rcx, 2            # rcx = n >> 2
    mov r8, rdi           # r8 = n
    and r8, 3             # r8 = n & 3

    # Vector loop (processes 4 doubles per iteration)
    test rcx, rcx
    jz .Lremainder

.Lvector_loop:
    vmovupd ymm1, [rsi]           # load 4 doubles from x
    vmovupd ymm2, [rdx]           # load 4 doubles from y
    vmulpd  ymm3, ymm1, ymm0      # ymm3 = a * x
    vaddpd  ymm3, ymm3, ymm2      # ymm3 = a*x + y
    vmovupd [rdx], ymm3           # store 4 doubles to y
    add rsi, 32                   # advance x by 4*8 bytes
    add rdx, 32                   # advance y by 4*8 bytes
    dec rcx
    jnz .Lvector_loop

# Scalar remainder loop (processes 1 double per iteration)
.Lremainder:
    test r8, r8
    jz .Ldone

    vzeroupper                    # avoid AVX-to-SSE transition penalty

.Lscalar_loop:
    movsd xmm1, [rsi]             # load 1 double from x
    mulsd xmm1, xmm0              # xmm1 = a * x
    addsd xmm1, [rdx]             # xmm1 += y
    movsd [rdx], xmm1             # store 1 double to y
    add rsi, 8                    # advance x by 8 bytes
    add rdx, 8                    # advance y by 8 bytes
    dec r8
    jnz .Lscalar_loop

.Ldone:
    ret

.size axpy, .-axpy
