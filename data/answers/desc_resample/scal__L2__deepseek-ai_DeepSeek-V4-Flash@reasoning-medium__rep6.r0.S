.text
.globl scal
.type scal, @function
scal:
    # n in %rdi, a in %xmm0, x in %rsi
    movq    %rdi, %rax           # rax = n
    vbroadcastsd %xmm0, %ymm1    # ymm1 = {a, a, a, a}
    cmpq    $4, %rax
    jl      .Ltail
.Lloop:
    vmovupd (%rsi), %ymm2       # load 4 doubles
    vmulpd  %ymm1, %ymm2, %ymm2 # multiply by a
    vmovupd %ymm2, (%rsi)       # store back
    addq    $32, %rsi
    subq    $4, %rax
    cmpq    $4, %rax
    jge     .Lloop
.Ltail:
    testq   %rax, %rax
    je      .Ldone
.Ltail_loop:
    movsd   (%rsi), %xmm2       # load one double
    mulsd   %xmm0, %xmm2        # multiply by a
    movsd   %xmm2, (%rsi)       # store
    addq    $8, %rsi
    decq    %rax
    jne     .Ltail_loop
.Ldone:
    ret
.size scal, .-scal
