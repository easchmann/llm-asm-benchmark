.section .text
.align 16
.globl axpy
.type axpy, @function

axpy:
    # RDI = n, XMM0 = a, RDX = x, RCX = y
    # Compute vector iteration count (n/4) and remainder (n%4)
    mov     rax, rdi            # rax = n
    shr     rax, 2              # rax = n / 4 (vector iterations)
    mov     r8, rdi             # r8 = n
    and     r8, 3               # r8 = n % 4 (remainder)

    # Broadcast scalar 'a' to all 4 lanes of YMM0
    vbroadcastsd ymm0, xmm0     # ymm0 = [a, a, a, a]

    # Vector loop: process 4 doubles per iteration
    test    rax, rax
    jz      .L_scalar_loop

.L_vector_loop:
    vmovupd ymm1, [rdx]         # load 4 doubles from x (unaligned)
    vmovupd ymm2, [rcx]         # load 4 doubles from y (unaligned)
    vmulpd  ymm1, ymm1, ymm0    # ymm1 = x * a
    vaddpd  ymm1, ymm1, ymm2    # ymm1 += y
    vmovupd [rcx], ymm1         # store 4 doubles to y (unaligned)

    add     rdx, 32             # advance x by 4*8 bytes
    add     rcx, 32             # advance y by 4*8 bytes
    dec     rax
    jnz     .L_vector_loop

    # Scalar remainder loop: process 1 double per iteration
.L_scalar_loop:
    test    r8, r8
    jz      .L_done

.L_scalar_iter:
    movsd   xmm1, [rdx]         # load 1 double from x
    mulsd   xmm1, xmm0          # xmm1 *= a (xmm0 still holds scalar a)
    addsd   xmm1, [rcx]         # xmm1 += y
    movsd   [rcx], xmm1         # store 1 double to y

    add     rdx, 8              # advance x by 8 bytes
    add     rcx, 8              # advance y by 8 bytes
    dec     r8
    jnz     .L_scalar_iter

.L_done:
    ret

.size axpy, .-axpy
