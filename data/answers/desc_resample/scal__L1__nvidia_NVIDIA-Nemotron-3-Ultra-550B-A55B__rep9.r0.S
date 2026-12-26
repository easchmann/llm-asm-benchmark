.section .text
.global scal
.type scal, @function
.align 16
scal:
    # Arguments:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double*)

    mov     rcx, rdi            # rcx = n
    test    rcx, rcx
    jle     .Lreturn            # Guard for n <= 0 (spec says n >= 1)

    vbroadcastsd ymm0, xmm0     # ymm0 = [a, a, a, a]; xmm0 retains a for scalar ops

    # --- Prologue: Align x to 32-byte boundary ---
    mov     rax, rsi
    and     eax, 31             # eax = misalignment in bytes (0-31)
    jz      .Lvector_loop_check # Already aligned

    # Calculate scalar elements needed to reach alignment (1, 2, or 3)
    mov     rdx, 32
    sub     rdx, rax            # rdx = bytes to next 32-byte boundary
    shr     rdx, 3              # rdx = element count (1, 2, or 3)

    # If total count fits in prologue, handle entirely with scalar loop
    cmp     rcx, rdx
    jle     .Lscalar_only

    # Process alignment elements
    sub     rcx, rdx            # rcx = remaining elements
.Lscalar_align_loop:
    movsd   xmm1, [rsi]
    mulsd   xmm1, xmm0
    movsd   [rsi], xmm1
    add     rsi, 8
    dec     rdx
    jnz     .Lscalar_align_loop

    # --- Main Vector Loop: Process 16 elements (4 YMM) per iteration ---
.Lvector_loop_check:
    cmp     rcx, 16
    jl      .Lvector_remainder_check

.Lvector_loop:
    vmovupd ymm1, [rsi]
    vmovupd ymm2, 32[rsi]
    vmovupd ymm3, 64[rsi]
    vmovupd ymm4, 96[rsi]

    vmulpd  ymm1, ymm1, ymm0
    vmulpd  ymm2, ymm2, ymm0
    vmulpd  ymm3, ymm3, ymm0
    vmulpd  ymm4, ymm4, ymm0

    vmovupd [rsi], ymm1
    vmovupd 32[rsi], ymm2
    vmovupd 64[rsi], ymm3
    vmovupd 96[rsi], ymm4

    add     rsi, 128
    sub     rcx, 16
    cmp     rcx, 16
    jge     .Lvector_loop

    # --- Vector Remainder: Process 4 elements (1 YMM) ---
.Lvector_remainder_check:
    cmp     rcx, 4
    jl      .Lscalar_loop

    vmovupd ymm1, [rsi]
    vmulpd  ymm1, ymm1, ymm0
    vmovupd [rsi], ymm1
    add     rsi, 32
    sub     rcx, 4

    # --- Scalar Cleanup: Process remaining 0-3 elements ---
.Lscalar_loop:
    test    rcx, rcx
    jz      .Lreturn
    movsd   xmm1, [rsi]
    mulsd   xmm1, xmm0
    movsd   [rsi], xmm1
    add     rsi, 8
    dec     rcx
    jnz     .Lscalar_loop

    # --- Scalar Only Path: n was small and misaligned ---
.Lscalar_only:
    test    rcx, rcx
    jz      .Lreturn
    movsd   xmm1, [rsi]
    mulsd   xmm1, xmm0
    movsd   [rsi], xmm1
    add     rsi, 8
    dec     rcx
    jnz     .Lscalar_only

.Lreturn:
    vzeroupper                  # Clean upper YMM state for SSE caller compatibility
    ret

.size scal, .-scal
