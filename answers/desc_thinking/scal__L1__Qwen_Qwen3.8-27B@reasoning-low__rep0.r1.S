.globl scal
.type scal, @function
.text

scal:
    # Arguments (System V ABI): rdi = n, xmm0 = a, rsi = x
    # n >= 1

    # Broadcast scalar a into ymm1 = [a, a, a, a]
    vmovap      %xmm0, %xmm1              # xmm1 = [a, garbage]
    vpshufd     $0, %xmm1, %xmm1         # xmm1 = [a, a]
    vinsertf128 $1, %xmm1, %ymm1, %ymm1  # ymm1 = [a, a, a, a]

    # Compute main-loop count (n/4) and tail count (n%4)
    movq        %rdi, %rax
    shrq        $2, %rax                  # rax = n / 4
    andq        $3, %rdi                  # rdi = n % 4

    # Main loop: process 4 doubles per iteration (32 bytes)
.Lmain:
    vmovupd     (%rsi), %ymm2
    vmulpd      %ymm2, %ymm1, %ymm2
    vmovupd     %ymm2, (%rsi)
    addq        $32, %rsi
    decq        %rax
    jnz         .Lmain

    # Tail: process remaining 0-3 elements with scalar multiply
.Ltail:
    testq       %rdi, %rdi
    je          .Ldone
    vmovsd      (%rsi), %xmm2
    vmulsd      %xmm0, %xmm2, %xmm2
    vmovsd      %xmm2, (%rsi)
    addq        $8, %rsi
    decq        %rdi
    jmp         .Ltail

.Ldone:
    vzeroupper
    ret

.size scal, .-scal
