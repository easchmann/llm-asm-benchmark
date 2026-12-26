    .text
    .globl scal
    .type scal, @function
scal:
    // rdi = n, xmm0 = a, rsi = x
    test %rdi, %rdi
    je .Ldone

    // Broadcast scalar a to all 4 lanes of ymm0 (AVX2)
    vbroadcastsd %xmm0, %ymm0

    mov %rdi, %rdx              // rdx = n (remaining count)

.Lloop_vec:
    cmp $4, %rdx                // loop while at least 4 elements remain
    jb .Ltail

    vmovupd (%rsi), %ymm1       // load 4 doubles
    vmulpd %ymm0, %ymm1, %ymm1  // multiply by a
    vmovupd %ymm1, (%rsi)       // store back

    add $32, %rsi               // advance pointer by 4*8 bytes
    sub $4, %rdx
    jmp .Lloop_vec

.Ltail:
    test %rdx, %rdx             // process remaining 0..3 elements
    je .Ldone

.Lloop_scalar:
    movsd (%rsi), %xmm1         // load one double
    mulsd %xmm0, %xmm1          // multiply by a
    movsd %xmm1, (%rsi)         // store back

    add $8, %rsi
    dec %rdx
    jnz .Lloop_scalar

.Ldone:
    vzeroupper                  // clear upper ymm state for caller
    ret
    .size scal, .-scal
