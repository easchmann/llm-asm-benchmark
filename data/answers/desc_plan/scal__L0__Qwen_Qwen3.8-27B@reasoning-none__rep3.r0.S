    .text
    .globl scal
    .type scal, @function

scal:
    # System V ABI: rdi = n, xmm0 = a, rsi = x
    # Save a in xmm1 for scalar use
    vmovsd  %xmm0, %xmm1
    # Broadcast a into ymm1 for vector use
    vbroadcastsd %xmm0, %ymm1

    # If n == 0, just return (defensive)
    test    %rdi, %rdi
    jz      .Lscal_done

    # Vector loop: process 4 doubles at a time
.Lscal_vec_loop:
    cmp     $4, %rdi
    jl      .Lscal_scalar_loop

    vmovupd (%rsi), %ymm0
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rsi)
    add     $32, %rsi
    sub     $4, %rdi
    jmp     .Lscal_vec_loop

    # Scalar tail loop: process remaining 1-3 doubles
.Lscal_scalar_loop:
    test    %rdi, %rdi
    jz      .Lscal_done

    movsd   (%rsi), %xmm0
    mulsd   %xmm1, %xmm0
    movsd   %xmm0, (%rsi)
    add     $8, %rsi
    sub     $1, %rdi
    jmp     .Lscal_scalar_loop

.Lscal_done:
    ret

    .size scal, .-scal
