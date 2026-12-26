    .text
    .globl scal
    .type scal, @function

scal:
    movq      %rdi, %rax          # rax = n
    vmovddup  %xmm0, %xmm0       # xmm0 = [a, a] (broadcast low 64-bit to both halves)

.Lmain:
    cmpq      $2, %rax
    jb        .Ltail
    vmulpd    (%rsi), %xmm0, %xmm1
    movpd     %xmm1, (%rsi)
    addq      $16, %rsi
    subq      $2, %rax
    jge       .Lmain

.Ltail:
    testq     %rax, %rax
    jz        .Ldone
    vmulsd    (%rsi), %xmm0, %xmm1
    movsd     %xmm1, (%rsi)
    decq      %rax

.Ldone:
    ret

    .size scal, .-scal
