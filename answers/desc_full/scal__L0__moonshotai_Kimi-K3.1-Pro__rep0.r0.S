    .text
    .globl scal
    .type scal, @function
scal:
    # rdi = n, xmm0 = a, rsi = x
    movq        %rdi, %rdx              # remaining element count
    vbroadcastsd %xmm0, %ymm1           # ymm1 = [a, a, a, a]

    # Process 16 elements per iteration.
.Lloop16:
    cmpq        $16, %rdx
    jb          .Lcheck4

    vmovupd     0(%rsi), %ymm2
    vmovupd     32(%rsi), %ymm3
    vmovupd     64(%rsi), %ymm4
    vmovupd     96(%rsi), %ymm5

    vmulpd      %ymm1, %ymm2, %ymm2
    vmulpd      %ymm1, %ymm3, %ymm3
    vmulpd      %ymm1, %ymm4, %ymm4
    vmulpd      %ymm1, %ymm5, %ymm5

    vmovupd     %ymm2, 0(%rsi)
    vmovupd     %ymm3, 32(%rsi)
    vmovupd     %ymm4, 64(%rsi)
    vmovupd     %ymm5, 96(%rsi)

    addq        $128, %rsi
    subq        $16, %rdx
    jmp         .Lloop16

    # Process groups of four while at least four elements remain.
.Lcheck4:
    cmpq        $4, %rdx
    jb          .Ltail

.Lloop4:
    vmovupd     (%rsi), %ymm2
    vmulpd      %ymm1, %ymm2, %ymm2
    vmovupd     %ymm2, (%rsi)

    addq        $32, %rsi
    subq        $4, %rdx
    cmpq        $4, %rdx
    jae         .Lloop4

    # Handle the final zero to three elements.
.Ltail:
    testq       %rdx, %rdx
    jz          .Ldone

.Ltail_loop:
    vmovsd      (%rsi), %xmm2
    vmulsd      %xmm0, %xmm2, %xmm2
    vmovsd      %xmm2, (%rsi)

    addq        $8, %rsi
    decq        %rdx
    jnz         .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size scal, .-scal
    .section .note.GNU-stack,"",@progbits
