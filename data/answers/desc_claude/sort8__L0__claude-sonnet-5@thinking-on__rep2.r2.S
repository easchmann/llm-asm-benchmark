.globl sort8
.text
sort8:
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %rdx            # rdx = n
    lea     (%rsi, %rdx, 8), %rdx # rdx = end pointer (a + n*8 bytes)
    mov     %rsi, %rax            # rax = current group pointer

.Lloop:
    cmp     %rdx, %rax
    jae     .Ldone

    mov     (%rax),  %r8
    mov     8(%rax),  %r9
    mov     16(%rax), %r10
    mov     24(%rax), %r11
    mov     32(%rax), %r12
    mov     40(%rax), %r13
    mov     48(%rax), %r14
    mov     56(%rax), %r15

    # {0,1}
    cmp     %r9, %r8
    mov     %r8, %rcx
    cmovg   %r9, %r8
    cmovg   %rcx, %r9
    # {2,3}
    cmp     %r11, %r10
    mov     %r10, %rcx
    cmovg   %r11, %r10
    cmovg   %rcx, %r11
    # {4,5}
    cmp     %r13, %r12
    mov     %r12, %rcx
    cmovg   %r13, %r12
    cmovg   %rcx, %r13
    # {6,7}
    cmp     %r15, %r14
    mov     %r14, %rcx
    cmovg   %r15, %r14
    cmovg   %rcx, %r15
    # {0,2}
    cmp     %r10, %r8
    mov     %r8, %rcx
    cmovg   %r10, %r8
    cmovg   %rcx, %r10
    # {1,3}
    cmp     %r11, %r9
    mov     %r9, %rcx
    cmovg   %r11, %r9
    cmovg   %rcx, %r11
    # {4,6}
    cmp     %r14, %r12
    mov     %r12, %rcx
    cmovg   %r14, %r12
    cmovg   %rcx, %r14
    # {5,7}
    cmp     %r15, %r13
    mov     %r13, %rcx
    cmovg   %r15, %r13
    cmovg   %rcx, %r15
    # {1,2}
    cmp     %r10, %r9
    mov     %r9, %rcx
    cmovg   %r10, %r9
    cmovg   %rcx, %r10
    # {5,6}
    cmp     %r14, %r13
    mov     %r13, %rcx
    cmovg   %r14, %r13
    cmovg   %rcx, %r14
    # {0,4}
    cmp     %r12, %r8
    mov     %r8, %rcx
    cmovg   %r12, %r8
    cmovg   %rcx, %r12
    # {3,7}
    cmp     %r15, %r11
    mov     %r11, %rcx
    cmovg   %r15, %r11
    cmovg   %rcx, %r15
    # {1,5}
    cmp     %r13, %r9
    mov     %r9, %rcx
    cmovg   %r13, %r9
    cmovg   %rcx, %r13
    # {2,6}
    cmp     %r14, %r10
    mov     %r10, %rcx
    cmovg   %r14, %r10
    cmovg   %rcx, %r14
    # {1,4}
    cmp     %r12, %r9
    mov     %r9, %rcx
    cmovg   %r12, %r9
    cmovg   %rcx, %r12
    # {3,6}
    cmp     %r14, %r11
    mov     %r11, %rcx
    cmovg   %r14, %r11
    cmovg   %rcx, %r14
    # {2,4}
    cmp     %r12, %r10
    mov     %r10, %rcx
    cmovg   %r12, %r10
    cmovg   %rcx, %r12
    # {3,5}
    cmp     %r13, %r11
    mov     %r11, %rcx
    cmovg   %r13, %r11
    cmovg   %rcx, %r13
    # {3,4}
    cmp     %r12, %r11
    mov     %r11, %rcx
    cmovg   %r12, %r11
    cmovg   %rcx, %r12

    mov     %r8,  (%rax)
    mov     %r9,  8(%rax)
    mov     %r10, 16(%rax)
    mov     %r11, 24(%rax)
    mov     %r12, 32(%rax)
    mov     %r13, 40(%rax)
    mov     %r14, 48(%rax)
    mov     %r15, 56(%rax)

    add     $64, %rax
    jmp     .Lloop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret
