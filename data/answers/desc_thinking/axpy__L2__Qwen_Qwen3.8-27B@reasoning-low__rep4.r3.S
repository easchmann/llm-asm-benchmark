    .text
    .globl axpy
    .type  axpy, @function

axpy:
    # %rdi = n
    # %xmm0 = a
    # %rsi  = x
    # %rdx  = y

    movsd     %xmm0, %xmm1                    # xmm1 low = a
    unpcklpd  %xmm1, %xmm1                   # xmm1 = [a, a]
    vinsertf128 $1, %xmm1, %xmm1, %ymm0      # ymm0 = [a, a, a, a]
    movq      %rdi, %rcx                      # rcx = n

    # Main loop: process 4 doubles per iteration
.Lmain_loop:
    cmpq      $4, %rcx
    jb        .Ltail
    vmulpd    (%rsi), %ymm0, %ymm2           # ymm2 = x[i..i+3] * a
    vaddpd    (%rdx), %ymm2, %ymm2           # ymm2 = y[i..i+3] + a*x[i..i+3]
    vmovupd   %ymm2, (%rdx)                  # store result back to y
    addq      $32, %rsi
    addq      $32, %rdx
    subq      $4, %rcx
    jmp       .Lmain_loop

    # Tail: process remaining 1-3 elements
.Ltail:
    testq     %rcx, %rcx
    je        .Ldone

.Ltail_loop:
    movsd     (%rsi), %xmm2
    mulsd     %xmm1, %xmm2
    addsd     (%rdx), %xmm2
    movsd     %xmm2, (%rdx)
    addq      $8, %rsi
    addq      $8, %rdx
    decq      %rcx
    jnz       .Ltail_loop

.Ldone:
    ret

    .size axpy, .-axpy
