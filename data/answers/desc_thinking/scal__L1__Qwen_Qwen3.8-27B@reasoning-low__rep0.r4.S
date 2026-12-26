.globl scal
.type scal, @function
.text

scal:
    # Arguments (System V ABI): rdi = n, xmm0 = a, rsi = x
    # n >= 1

    # Main loop: process 2 doubles per iteration (16 bytes)
    movq        %rdi, %rax
    shrq        $1, %rax                  # rax = n / 2
    andq        $1, %rdi                  # rdi = n % 2

.Lmain:
    vmovupd     (%rsi), %xmm2
    vmulpd      %xmm0, %xmm2, %xmm2
    vmovupd     %xmm2, (%rsi)
    addq        $16, %rsi
    decq        %rax
    jnz         .Lmain

    # Tail: process remaining 0-1 element
.Ltail:
    testq       %rdi, %rdi
    je          .Ldone
    vmulsd      (%rsi), %xmm0, %xmm1
    vmovsd      %xmm1, (%rsi)

.Ldone:
    vzeroupper
    ret

.size scal, .-scal
