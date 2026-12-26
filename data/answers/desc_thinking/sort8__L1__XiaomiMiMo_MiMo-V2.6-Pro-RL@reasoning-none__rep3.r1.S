.globl sort8

.text
# void sort8(long n, long *a)
# n in %rdi, a in %rsi
sort8:
    testq %rdi, %rdi
    jle .done_main

    xorq %r11, %r11

.loop_outer:
    cmpq %rdi, %r11
    jge .done_main

    leaq (%rsi, %r11, 8), %r8
    movq $1, %r9
.iter:
    cmpq $8, %r9
    jge .group_done
    movq (%r8, %r9, 8), %rax
    movq %r9, %r10
.inner:
    testq %r10, %r10
    jle .inner_done
    decq %r10
    movq (%r8, %r10, 8), %rdx
    cmpq %rdx, %rax
    jge .write_x
    movq %rdx, 8(%r8, %r10, 8)
    jmp .inner
.write_x:
    incq %r10
    movq %rax, (%r8, %r10, 8)
    jmp .after
.inner_done:
    movq %rax, (%r8, %r10, 8)
.after:
    incq %r9
    jmp .iter

.group_done:
    addq $8, %r11
    jmp .loop_outer

.done_main:
    ret
