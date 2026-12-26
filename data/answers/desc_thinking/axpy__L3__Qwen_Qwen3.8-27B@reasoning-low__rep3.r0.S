    .globl axpy

    .text
    .p2align 4

axpy:
    # System V ABI:
    #   %rdi  = n
    #   %xmm0 = a
    #   %rsi  = x (const double *)
    #   %rdx  = y (double *)

    mov     %rsi, %rcx        # rcx = x pointer
    mov     %rdx, %r8         # r8  = y pointer
    mov     %rdi, %r9         # r9  = n

    # Broadcast scalar a into all 4 lanes of a YMM register
    vbroadcastsd %xmm0, %ymm1

    # Split n into (main_count, remainder)
    mov     %r9, %rax
    shr     $2, %rax          # rax = n / 4  (main loop iterations)
    and     $3, %r9           # r9  = n % 4  (remainder elements)

    # ---- Main loop: 4 doubles per iteration (AVX2, 256-bit) ----
    test    %rax, %rax
    je      .Lmain_done

.Lmain_loop:
    vmovupd (%rcx), %ymm2     # load 4 x values
    vmulpd  %ymm1, %ymm2, %ymm2  # x * a
    vmovupd (%r8), %ymm3      # load 4 y values
    vaddpd  %ymm2, %ymm3, %ymm3  # y + a*x
    vmovupd %ymm3, (%r8)      # store result back to y
    add     $32, %rcx
    add     $32, %r8
    dec     %rax
    jne     .Lmain_loop

.Lmain_done:
    # ---- Remainder: 0 to 3 scalar elements ----
    test    %r9, %r9
    jz      .Ldone

    # element 0
    movsd   (%rcx), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%r8), %xmm2
    movsd   %xmm2, (%r8)
    add     $8, %rcx
    add     $8, %r8
    dec     %r9
    jz      .Ldone

    # element 1
    movsd   (%rcx), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%r8), %xmm2
    movsd   %xmm2, (%r8)
    add     $8, %rcx
    add     $8, %r8
    dec     %r9
    jz      .Ldone

    # element 2
    movsd   (%rcx), %xmm2
    mulsd   %xmm0, %xmm2
    addsd   (%r8), %xmm2
    movsd   %xmm2, (%r8)

.Ldone:
    vzeroupper
    ret
