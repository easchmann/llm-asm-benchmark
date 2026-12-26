.globl sort8
sort8:
    pushq   %r12
    pushq   %r13
    
    shrq    $3, %rdi
    testq   %rdi, %rdi
    jz      .Ldone
    
.Lloop:
    movq    (%rsi), %rax
    movq    8(%rsi), %rcx
    movq    16(%rsi), %rdx
    movq    24(%rsi), %r8
    movq    32(%rsi), %r9
    movq    40(%rsi), %r10
    movq    48(%rsi), %r11
    movq    56(%rsi), %r12
    
    # i=1
    cmpq    %rcx, %rax
    jge     .Li1
    movq    %rax, %r13
    movq    %rcx, %rax
    movq    %r13, %rcx
.Li1:
    # i=2
    cmpq    %rdx, %rcx
    jge     .Li2a
    movq    %rdx, %r13
    movq    %rcx, %rdx
    movq    %r13, %rcx
.Li2a:
    cmpq    %rcx, %rax
    jge     .Li2b
    movq    %rcx, %r13
    movq    %rax, %rcx
    movq    %r13, %rax
.Li2b:
    # i=3
    cmpq    %r8, %rdx
    jge     .Li3a
    movq    %r8, %r13
    movq    %rdx, %r8
    movq    %r13, %rdx
.Li3a:
    cmpq    %rdx, %rcx
    jge     .Li3b
    movq    %rdx, %r13
    movq    %rcx, %rdx
    movq    %r13, %rcx
.Li3b:
    cmpq    %rcx, %rax
    jge     .Li3c
    movq    %rcx, %r13
    movq    %rax, %rcx
    movq    %r13, %rax
.Li3c:
    # i=4
    cmpq    %r9, %r8
    jge     .Li4a
    movq    %r9, %r13
    movq    %r8, %r9
    movq    %r13, %r8
.Li4a:
    cmpq    %r8, %rdx
    jge     .Li4b
    movq    %r8, %r13
    movq    %rdx, %r8
    movq    %r13, %rdx
.Li4b:
    cmpq    %rdx, %rcx
    jge     .Li4c
    movq    %rdx, %r13
    movq    %rcx, %rdx
    movq    %r13, %rcx
.Li4c:
    cmpq    %rcx, %rax
    jge     .Li4d
    movq    %rcx, %r13
    movq    %rax, %rcx
    movq    %r13, %rax
.Li4d:
    # i=5
    cmpq    %r10, %r9
    jge     .Li5a
    movq    %r10, %r13
    movq    %r9, %r10
    movq    %r13, %r9
.Li5a:
    cmpq    %r9, %r8
    jge     .Li5b
    movq    %r9, %r13
    movq    %r8, %r9
    movq    %r13, %r8
.Li5b:
    cmpq    %r8, %rdx
    jge     .Li5c
    movq    %r8, %r13
    movq    %rdx, %r8
    movq    %r13, %rdx
.Li5c:
    cmpq    %rdx, %rcx
    jge     .Li5d
    movq    %rdx, %r13
    movq    %rcx, %rdx
    movq    %r13, %rcx
.Li5d:
    cmpq    %rcx, %rax
    jge     .Li5e
    movq    %rcx, %r13
    movq    %rax, %rcx
    movq    %r13, %rax
.Li5e:
    # i=6
    cmpq    %r11, %r10
    jge     .Li6a
    movq    %r11, %r13
    movq    %r10, %r11
    movq    %r13, %r10
.Li6a:
    cmpq    %r10, %r9
    jge     .Li6b
    movq    %r10, %r13
    movq    %r9, %r10
    movq    %r13, %r9
.Li6b:
    cmpq    %r9, %r8
    jge     .Li6c
    movq    %r9, %r13
    movq    %r8, %r9
    movq    %r13, %r8
.Li6c:
    cmpq    %r8, %rdx
    jge     .Li6d
    movq    %r8, %r13
    movq    %rdx, %r8
    movq    %r13, %rdx
.Li6d:
    cmpq    %rdx, %rcx
    jge     .Li6e
    movq    %rdx, %r13
    movq    %rcx, %rdx
    movq    %r13, %rcx
.Li6e:
    cmpq    %rcx, %rax
    jge     .Li6f
    movq    %rcx, %r13
    movq    %rax, %rcx
    movq    %r13, %rax
.Li6f:
    # i=7
    cmpq    %r12, %r11
    jge     .Li7a
    movq    %r12, %r13
    movq    %r11, %r12
    movq    %r13, %r11
.Li7a:
    cmpq    %r11, %r10
    jge     .Li7b
    movq    %r11, %r13
    movq    %r10, %r11
    movq    %r13, %r10
.Li7b:
    cmpq    %r10, %r9
    jge     .Li7c
    movq    %r10, %r13
    movq    %r9, %r10
    movq    %r13, %r9
.Li7c:
    cmpq    %r9, %r8
    jge     .Li7d
    movq    %r9, %r13
    movq    %r8, %r9
    movq    %r13, %r8
.Li7d:
    cmpq    %r8, %rdx
    jge     .Li7e
    movq    %r8, %r13
    movq    %rdx, %r8
    movq    %r13, %rdx
.Li7e:
    cmpq    %rdx, %rcx
    jge     .Li7f
    movq    %rdx, %r13
    movq    %rcx, %rdx
    movq    %r13, %rcx
.Li7f:
    cmpq    %rcx, %rax
    jge     .Li7g
    movq    %rcx, %r13
    movq    %rax, %rcx
    movq    %r13, %rax
.Li7g:
    movq    %rax, (%rsi)
    movq    %rcx, 8(%rsi)
    movq    %rdx, 16(%rsi)
    movq    %r8, 24(%rsi)
    movq    %r9, 32(%rsi)
    movq    %r10, 40(%rsi)
    movq    %r11, 48(%rsi)
    movq    %r12, 56(%rsi)
    
    addq    $64, %rsi
    decq    %rdi
    jnz     .Lloop
    
.Ldone:
    popq    %r13
    popq    %r12
    ret
