.text
.globl axpy
.type axpy, @function
axpy:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double*)
    # rdx = y (double*)

    # Broadcast scalar 'a' to all lanes of ymm0.
    # xmm0 is preserved for scalar remainder loop.
    vbroadcastsd    %xmm0, %ymm0

    # Save original n in r8 for remainder calculation.
    mov     %rdi, %r8

    # If n <= 3, skip vector loop entirely.
    cmp     $3, %r8
    jbe     .L_scalar_loop

    # Vector loop counter: n / 4
    shr     $2, %rdi            # rdi = n / 4

    # Main vector loop (unrolled 4x, processes 16 doubles per iteration)
    cmp     $4, %rdi
    jl      .L_vector_loop_simple

.L_vector_loop_unrolled:
    # Iteration 1
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vfmadd231pd   %ymm0, %ymm1, %ymm2   # ymm2 = a * x + y
    vmovupd %ymm2, (%rdx)

    # Iteration 2
    vmovupd 32(%rsi), %ymm1
    vmovupd 32(%rdx), %ymm2
    vfmadd231pd   %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, 32(%rdx)

    # Iteration 3
    vmovupd 64(%rsi), %ymm1
    vmovupd 64(%rdx), %ymm2
    vfmadd231pd   %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, 64(%rdx)

    # Iteration 4
    vmovupd 96(%rsi), %ymm1
    vmovupd 96(%rdx), %ymm2
    vfmadd231pd   %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, 96(%rdx)

    add     $128, %rsi          # 4 * 32 bytes
    add     $128, %rdx
    sub     $4, %rdi
    cmp     $4, %rdi
    jge     .L_vector_loop_unrolled

.L_vector_loop_simple:
    test    %rdi, %rdi
    je      .L_remainder

.L_vector_loop:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vfmadd231pd   %ymm0, %ymm1, %ymm2
    vmovupd %ymm2, (%rdx)
    add     $32, %rsi
    add     $32, %rdx
    dec     %rdi
    jne     .L_vector_loop

.L_remainder:
    # Calculate remainder: n % 4
    and     $3, %r8
    je      .L_done

.L_scalar_loop:
    # Load y[i]
    vmovsd  (%rdx), %xmm1
    # FMA: xmm1 = a * x[i] + y[i]  (x[i] loaded from memory)
    # vfmadd231sd src3, src2, dest  -> dest = src2 * src3 + dest
    # src2 must be register (%xmm0 = a), src3 can be memory (%rsi = x)
    vfmadd231sd   (%rsi), %xmm0, %xmm1
    # Store y[i]
    vmovsd  %xmm1, (%rdx)

    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jne     .L_scalar_loop

.L_done:
    # Clean upper YMM state for SSE compatibility
    vzeroupper
    ret

.size axpy, .-axpy
