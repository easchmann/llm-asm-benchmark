.text
.globl sort8
.type sort8, @function

# Register assignments while sorting one group:
#   v[0] = %rax, v[1] = %rcx, v[2] = %rdx, v[3] = %r8
#   v[4] = %r9,  v[5] = %r10, v[6] = %r11, v[7] = %rbx
#   %rbp = temporary, %rsi = current group, %rdi = end pointer

# Signed compare-exchange: *lo = min(*lo, *hi), *hi = max(*lo, *hi).
.macro CE lo, hi
    movq    \lo, %rbp
    cmpq    \hi, \lo
    cmovg   \hi, \lo
    cmovg   %rbp, \hi
.endm

sort8:
    pushq   %rbx
    pushq   %rbp

    # End address = a + n (n is a count of 8-byte elements).
    leaq    (%rsi,%rdi,8), %rdi

.Lsort8_group:
    movq     0(%rsi), %rax
    movq     8(%rsi), %rcx
    movq    16(%rsi), %rdx
    movq    24(%rsi), %r8
    movq    32(%rsi), %r9
    movq    40(%rsi), %r10
    movq    48(%rsi), %r11
    movq    56(%rsi), %rbx

    CE      %rax, %rcx       # {0, 1}
    CE      %rdx, %r8        # {2, 3}
    CE      %r9,  %r10       # {4, 5}
    CE      %r11, %rbx       # {6, 7}
    CE      %rax, %rdx       # {0, 2}
    CE      %rcx, %r8        # {1, 3}
    CE      %r9,  %r11       # {4, 6}
    CE      %r10, %rbx       # {5, 7}
    CE      %rcx, %rdx       # {1, 2}
    CE      %r10, %r11       # {5, 6}
    CE      %rax, %r9        # {0, 4}
    CE      %r8,  %rbx       # {3, 7}
    CE      %rcx, %r10       # {1, 5}
    CE      %rdx, %r11       # {2, 6}
    CE      %rcx, %r9        # {1, 4}
    CE      %r8,  %r11       # {3, 6}
    CE      %rdx, %r9        # {2, 4}
    CE      %r8,  %r10       # {3, 5}
    CE      %r8,  %r9        # {3, 4}

    movq    %rax,   0(%rsi)
    movq    %rcx,   8(%rsi)
    movq    %rdx,  16(%rsi)
    movq    %r8,   24(%rsi)
    movq    %r9,   32(%rsi)
    movq    %r10,  40(%rsi)
    movq    %r11,  48(%rsi)
    movq    %rbx,  56(%rsi)

    addq    $64, %rsi
    cmpq    %rdi, %rsi
    jne     .Lsort8_group

    popq    %rbp
    popq    %rbx
    ret

.purgem CE
.size sort8, .-sort8

.section .note.GNU-stack,"",@progbits
