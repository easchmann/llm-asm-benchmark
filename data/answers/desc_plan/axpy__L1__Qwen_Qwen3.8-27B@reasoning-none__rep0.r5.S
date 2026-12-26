    .text
    .globl axpy
    .type axpy, @function

axpy:
    # Arguments:
    #   rdi  : n
    #   xmm0 : a
    #   rsi  : x
    #   rdx  : y

    # Build ymm1 = [a, a, a, a] from scalar a in xmm0
    # xmm0 contains a in its lower 64 bits
    vmovq       %xmm0, %xmm1          # xmm1 lower 64 = a, upper 64 = 0
    vinsertf128 $0, %xmm1, %ymm0, %ymm1   # ymm1 = [a, 0, 0, 0]
    vinsertf128 $1, %xmm1, %ymm1, %ymm1   # ymm1 = [a, 0, a, 0]
    vpermilpd   $0, %ymm1, %ymm1         # duplicate elem 0 of each 128-bit lane: [a,a,a,a]

    # Vector loop: process 4 doubles at a time while rdi >= 4
    cmpq        $4, %rdi
    jb          .Lremainder

.Lvector_loop:
    vmovapd     (%rsi), %ymm0
    vmovapd     (%rdx), %ymm2
    vmulpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm0, %ymm2, %ymm2
    vmovapd     %ymm2, (%rdx)

    addq        $32, %rsi
    addq        $32, %rdx
    subq        $4, %rdi

    cmpq        $4, %rdi
    jge         .Lvector_loop

.Lremainder:
    testq       %rdi, %rdi
    jz          .Ldone

.Lscalar_loop:
    vmovsd      (%rsi), %xmm2
    vmulsd      %xmm0, %xmm2, %xmm2
    vmovsd      (%rdx), %xmm3
    vaddsd      %xmm2, %xmm3, %xmm3
    vmovsd      %xmm3, (%rdx)

    addq        $8, %rsi
    addq        $8, %rdx
    decq        %rdi

    testq       %rdi, %rdi
    jnz         .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
    .section .note.GNU-stack,"",@progbits
