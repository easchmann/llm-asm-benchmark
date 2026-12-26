.section .text
.globl scal
.type scal, @function
scal:
    # void scal(long n, double a, double *x)
    # rdi = n (count)
    # xmm0 = a (scalar)
    # rsi = x (pointer)

    # Broadcast scalar 'a' to all 4 lanes of ymm0
    vbroadcastsd    ymm0, xmm0

    mov             rcx, rdi            # rcx = n
    cmp             rcx, 16
    jl              .L_remainder_vec    # If n < 16, skip unrolled loop

    # Main loop: process 16 elements (4 ymm registers = 128 bytes) per iteration
    .p2align 4
.L_loop_16:
    vmovupd         ymm1, [rsi]
    vmovupd         ymm2, 32[rsi]
    vmovupd         ymm3, 64[rsi]
    vmovupd         ymm4, 96[rsi]

    vmulpd          ymm1, ymm1, ymm0
    vmulpd          ymm2, ymm2, ymm0
    vmulpd          ymm3, ymm3, ymm0
    vmulpd          ymm4, ymm4, ymm0

    vmovupd         [rsi], ymm1
    vmovupd         32[rsi], ymm2
    vmovupd         64[rsi], ymm3
    vmovupd         96[rsi], ymm4

    add             rsi, 128
    sub             rcx, 16
    cmp             rcx, 16
    jge             .L_loop_16

    # Remainder vector loop: process 4 elements per iteration
.L_remainder_vec:
    cmp             rcx, 4
    jl              .L_scalar_loop

.L_loop_4:
    vmovupd         ymm1, [rsi]
    vmulpd          ymm1, ymm1, ymm0
    vmovupd         [rsi], ymm1
    add             rsi, 32
    sub             rcx, 4
    cmp             rcx, 4
    jge             .L_loop_4

    # Scalar cleanup: process 1 element per iteration
.L_scalar_loop:
    test            rcx, rcx
    jz              .L_done

.L_loop_1:
    vmovsd          xmm1, [rsi]
    vmulsd          xmm1, xmm1, xmm0    # xmm0 still holds original scalar 'a'
    vmovsd          [rsi], xmm1
    add             rsi, 8
    dec             rcx
    jnz             .L_loop_1

.L_done:
    vzeroupper                      # Clean upper YMM state for SSE compatibility
    ret

.size scal, .-scal
