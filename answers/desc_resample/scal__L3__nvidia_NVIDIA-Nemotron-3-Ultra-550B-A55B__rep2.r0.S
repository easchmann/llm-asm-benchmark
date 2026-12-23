.text
.globl scal
.type scal, @function
scal:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double*)

    # Broadcast scalar 'a' to all 4 lanes of ymm1
    vbroadcastsd ymm1, xmm0

    mov rcx, rdi            # rcx = n
    cmp rcx, 4
    jl .L_scalar_loop       # If n < 4, skip vector loop

.L_vector_loop:
    vmovupd ymm0, (%rsi)    # Load 4 doubles (unaligned)
    vmulpd  ymm0, ymm0, ymm1 # Multiply by a
    vmovupd (%rsi), ymm0    # Store 4 doubles
    add     $32, %rsi       # Advance pointer by 4 * 8 bytes
    sub     $4, %rcx        # Decrement count by 4
    cmp     $4, %rcx
    jge     .L_vector_loop  # Continue while count >= 4

.L_scalar_loop:
    test    %rcx, %rcx
    jz      .L_done
    movsd   xmm0, (%rsi)    # Load 1 double
    mulsd   xmm0, xmm1      # Multiply by a (low 64 bits of ymm1)
    movsd   (%rsi), xmm0    # Store 1 double
    add     $8, %rsi        # Advance pointer by 8 bytes
    dec     %rcx
    jnz     .L_scalar_loop

.L_done:
    vzeroupper              # Clear upper YMM state for ABI compliance
    ret

.size scal, .-scal
