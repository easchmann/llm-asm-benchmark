    .text
    .globl scal

    scal:
        # System V calling convention:
        #   rdi  = n
        #   xmm0 = a
        #   rsi  = x

        # Broadcast scalar a into all four YMM lanes
        vbroadcastsd %xmm0, %ymm0

        # Compute remainder (n mod 4) and aligned count (n & ~3)
        movq      %rdi, %rcx
        andq      $3, %rcx          # rcx = n % 4  (remainder count)
        andq      $-4, %rdi         # rdi = n & ~3 (elements in main loop)

        # --- Main loop: process 4 doubles (32 bytes) per iteration ---
    .Lmain:
        testq     %rdi, %rdi
        jle       .Lremainder
        vmovupd   (%rsi), %ymm1     # load 4 doubles
        vmulpd    %ymm0, %ymm1, %ymm1  # multiply by a
        vmovupd   %ymm1, (%rsi)     # store back
        addq      $32, %rsi
        subq      $4, %rdi
        jmp       .Lmain

        # --- Remainder: handle 0-3 remaining elements scalar ---
    .Lremainder:
        testq     %rcx, %rcx
        jle       .Ldone
    .Lrem_loop:
        vmovsd    (%rsi), %xmm1     # load x[i]
        vmulsd    %xmm0, %xmm1, %xmm1  # multiply by a
        vmovsd    %xmm1, (%rsi)     # store back
        addq      $8, %rsi
        subq      $1, %rcx
        jg        .Lrem_loop

    .Ldone:
        vzeroupper
        ret
