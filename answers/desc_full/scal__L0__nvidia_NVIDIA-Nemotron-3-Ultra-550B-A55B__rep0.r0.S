.section .text
.globl scal
.type scal, @function
scal:
    # Arguments:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (double *)

    # Broadcast scalar 'a' to vector registers
    vbroadcastsd ymm0, xmm0      # ymm0 = {a, a, a, a} for 256-bit ops
    vbroadcastsd xmm1, xmm0      # xmm1 = {a, a}      for 128-bit ops

    # Handle small n (<= 3) immediately
    cmp $3, rdi
    jbe .L_small_n

    # Main vector loop: process 16 elements (4 ymm registers) per iteration
    mov rdi, rcx                 # rcx = n
    shr $4, rcx                  # rcx = n / 16 (iteration count)
    jz .L_remainder              # If n < 16, skip main loop

    .p2align 4
.L_loop16:
    # Load 4 vectors (16 doubles)
    vmovupd (%rsi), ymm2
    vmovupd 32(%rsi), ymm3
    vmovupd 64(%rsi), ymm4
    vmovupd 96(%rsi), ymm5

    # Multiply by a
    vmulpd ymm0, ymm2, ymm2
    vmulpd ymm0, ymm3, ymm3
    vmulpd ymm0, ymm4, ymm4
    vmulpd ymm0, ymm5, ymm5

    # Store results
    vmovupd ymm2, (%rsi)
    vmovupd ymm3, 32(%rsi)
    vmovupd ymm4, 64(%rsi)
    vmovupd ymm5, 96(%rsi)

    add $128, %rsi               # Advance pointer by 16 * 8 bytes
    dec rcx
    jnz .L_loop16

.L_remainder:
    # Process remaining elements (n % 16)
    # rdi still holds original n
    mov rdi, rax
    and $15, rax                 # rax = n % 16

    cmp $12, rax
    jae .L_rem12
    cmp $8, rax
    jae .L_rem8
    cmp $4, rax
    jae .L_rem4
    # 0-3 elements remaining
    jmp .L_scalar_cleanup

.L_rem12:
    vmovupd (%rsi), ymm2
    vmovupd 32(%rsi), ymm3
    vmovupd 64(%rsi), ymm4
    vmulpd ymm0, ymm2, ymm2
    vmulpd ymm0, ymm3, ymm3
    vmulpd ymm0, ymm4, ymm4
    vmovupd ymm2, (%rsi)
    vmovupd ymm3, 32(%rsi)
    vmovupd ymm4, 64(%rsi)
    add $96, %rsi
    sub $12, rax
    jmp .L_scalar_cleanup

.L_rem8:
    vmovupd (%rsi), ymm2
    vmovupd 32(%rsi), ymm3
    vmulpd ymm0, ymm2, ymm2
    vmulpd ymm0, ymm3, ymm3
    vmovupd ymm2, (%rsi)
    vmovupd ymm3, 32(%rsi)
    add $64, %rsi
    sub $8, rax
    jmp .L_scalar_cleanup

.L_rem4:
    vmovupd (%rsi), ymm2
    vmulpd ymm0, ymm2, ymm2
    vmovupd ymm2, (%rsi)
    add $32, %rsi
    sub $4, rax

.L_scalar_cleanup:
    # rax contains 0, 1, 2, or 3
    test rax, rax
    jz .L_exit
    cmp $2, rax
    jae .L_two_or_three
    # 1 element
    vmovsd (%rsi), xmm2
    vmulsd xmm1, xmm2, xmm2
    vmovsd xmm2, (%rsi)
    jmp .L_exit

.L_two_or_three:
    # 2 elements
    vmovupd (%rsi), xmm2
    vmulpd xmm1, xmm2, xmm2
    vmovupd xmm2, (%rsi)
    sub $2, rax
    jz .L_exit
    # 3rd element
    vmovsd 16(%rsi), xmm2
    vmulsd xmm1, xmm2, xmm2
    vmovsd xmm2, 16(%rsi)
    jmp .L_exit

.L_small_n:
    # n is 1, 2, or 3
    mov rdi, rax
    jmp .L_scalar_cleanup

.L_exit:
    vzeroupper
    ret

.size scal, .-scal
