.globl scal
.type scal, @function
scal:
    # Arguments:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (double *)

    # Broadcast scalar a to all lanes of ymm0
    vbroadcastsd    %xmm0, %ymm0

    # Compute number of 4-element chunks
    mov     %rdi, %rcx
    shr     $2, %rcx          # rcx = n / 4
    test    %rcx, %rcx
    jz      .Lremainder

    .p2align 4
.Lvector_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    add     $32, %rsi         # advance pointer by 4*8 = 32 bytes
    dec     %rcx
    jnz     .Lvector_loop

.Lremainder:
    # Handle remaining 1-3 elements
    and     $3, %rdi          # rdi = n % 4
    jz      .Ldone

    .p2align 4
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    add     $8, %rsi
    dec     %rdi
    jnz     .Lscalar_loop

.Ldone:
    ret
.size scal, .-scal
