.globl sort8
.type sort8, @function
sort8:
    pushq   %rbx            # save callee-saved registers
    pushq   %r12
    movq    %rsi, %r12      # r12 = current pointer (a)
    movq    %rdi, %r11      # r11 = n
    leaq    (%r12,%r11,8), %r11   # r11 = end pointer (a + n*8)

.loop:
    cmpq    %r12, %r11
    jge     .done

    # Load 8 elements
    movq    (%r12), %rax            # v0
    movq    8(%r12), %rcx           # v1
    movq    16(%r12), %rdx          # v2
    movq    24(%r12), %rsi          # v3
    movq    32(%r12), %rdi          # v4
    movq    40(%r12), %r8           # v5
    movq    48(%r12), %r9           # v6
    movq    56(%r12), %rbx          # v7

    # Sorting network (19 compare-swaps) using %r10 as temporary
    # {0,1}
    cmpq    %rcx, %rax
    movq    %rax, %r10
    cmovg   %rcx, %rax
    cmovg   %r10, %rcx
    # {2,3}
    cmpq    %rsi, %rdx
    movq    %rdx, %r10
    cmovg   %rsi, %rdx
    cmovg   %r10, %rsi
    # {4,5}
    cmpq    %r8, %rdi
    movq    %rdi, %r10
    cmovg   %r8, %rdi
    cmovg   %r10, %r8
    # {6,7}
    cmpq    %rbx, %r9
    movq    %r9, %r10
    cmovg   %rbx, %r9
    cmovg   %r10, %rbx
    # {0,2}
    cmpq    %rdx, %rax
    movq    %rax, %r10
    cmovg   %rdx, %rax
    cmovg   %r10, %rdx
    # {1,3}
    cmpq    %rsi, %rcx
    movq    %rcx, %r10
    cmovg   %rsi, %rcx
    cmovg   %r10, %rsi
    # {4,6}
    cmpq    %r9, %rdi
    movq    %rdi, %r10
    cmovg   %r9, %rdi
    cmovg   %r10, %r9
    # {5,7}
    cmpq    %rbx, %r8
    movq    %r8, %r10
    cmovg   %rbx, %r8
    cmovg   %r10, %rbx
    # {1,2}
    cmpq    %rdx, %rcx
    movq    %rcx, %r10
    cmovg   %rdx, %rcx
    cmovg   %r10, %rdx
    # {5,6}
    cmpq    %r9, %r8
    movq    %r8, %r10
    cmovg   %r9, %r8
    cmovg   %r10, %r9
    # {0,4}
    cmpq    %rdi, %rax
    movq    %rax, %r10
    cmovg   %rdi, %rax
    cmovg   %r10, %rdi
    # {3,7}
    cmpq    %rbx, %rsi
    movq    %rsi, %r10
    cmovg   %rbx, %rsi
    cmovg   %r10, %rbx
    # {1,5}
    cmpq    %r8, %rcx
    movq    %rcx, %r10
    cmovg   %r8, %rcx
    cmovg   %r10, %r8
    # {2,6}
    cmpq    %r9, %rdx
    movq    %rdx, %r10
    cmovg   %r9, %rdx
    cmovg   %r10, %r9
    # {1,4}
    cmpq    %rdi, %rcx
    movq    %rcx, %r10
    cmovg   %rdi, %rcx
    cmovg   %r10, %rdi
    # {3,6}
    cmpq    %r9, %rsi
    movq    %rsi, %r10
    cmovg   %r9, %rsi
    cmovg   %r10, %r9
    # {2,4}
    cmpq    %rdi, %rdx
    movq    %rdx, %r10
    cmovg   %rdi, %rdx
    cmovg   %r10, %rdi
    # {3,5}
    cmpq    %r8, %rsi
    movq    %rsi, %r10
    cmovg   %r8, %rsi
    cmovg   %r10, %r8
    # {3,4}
    cmpq    %rdi, %rsi
    movq    %rsi, %r10
    cmovg   %rdi, %rsi
    cmovg   %r10, %rdi

    # Store 8 elements
    movq    %rax, (%r12)
    movq    %rcx, 8(%r12)
    movq    %rdx, 16(%r12)
    movq    %rsi, 24(%r12)
    movq    %rdi, 32(%r12)
    movq    %r8,  40(%r12)
    movq    %r9,  48(%r12)
    movq    %rbx, 56(%r12)

    addq    $64, %r12
    jmp     .loop

.done:
    popq    %r12
    popq    %rbx
    ret
.size sort8, .-sort8
