    .text
    .globl axpy
    .type axpy, @function
    .p2align 4

axpy:
    # Parameters (System V AMD64 ABI):
    #   %rdi  = n
    #   %xmm0 = a
    #   %rsi  = x
    #   %rdx  = y
    #
    # Only caller-saved registers are used.

    # Broadcast scalar a into 256-bit ymm2
    vmovsd      %xmm0, %xmm2
    vshufpd     $0, %xmm2, %xmm2, %xmm2       # [a, a, a, a] in 128 bits
    vmovdqa     %xmm2, %xmm3
    vinsertf128 $1, %xmm3, %ymm2, %ymm2       # ymm2 = [a,a,a,a,a,a,a,a]

    # --- Main loop: 8 doubles per iteration ---
    cmpq        $7, %rdi
    jb          .Ltail4

.Lmain8:
    vmovupd     (%rsi), %ymm0
    vmulpd      %ymm2, %ymm0
    vaddpd      (%rdx), %ymm0, %ymm0
    vmovupd     %ymm0, (%rdx)

    vmovupd     32(%rsi), %ymm0
    vmulpd      %ymm2, %ymm0
    vaddpd      32(%rdx), %ymm0, %ymm0
    vmovupd     %ymm0, 32(%rdx)

    addq        $64, %rsi
    addq        $64, %rdx
    subq        $8, %rdi
    cmpq        $7, %rdi
    jae         .Lmain8

    # --- Tail: 4 doubles per iteration ---
.Ltail4:
    cmpq        $3, %rdi
    jb          .Ltail1

.Ltail4_loop:
    vmovupd     (%rsi), %ymm0
    vmulpd      %ymm2, %ymm0
    vaddpd      (%rdx), %ymm0, %ymm0
    vmovupd     %ymm0, (%rdx)

    addq        $32, %rsi
    addq        $32, %rdx
    subq        $4, %rdi
    cmpq        $3, %rdi
    jae         .Ltail4_loop

    # --- Remainder: 1 double per iteration ---
.Ltail1:
    testq       %rdi, %rdi
    jz          .Ldone

.Ltail1_loop:
    vmulsd      (%rsi), %xmm0, %xmm4
    vaddsd      (%rdx), %xmm4, %xmm4
    vmovsd      %xmm4, (%rdx)
    addq        $8, %rsi
    addq        $8, %rdx
    decq        %rdi
    jnz         .Ltail1_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
