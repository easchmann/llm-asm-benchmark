.globl sort8
.text
.type sort8,@function

sort8:
    # rdi = n, rsi = a
    testq %rdi, %rdi
    jle .Ldone

    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    pushq %rbx

    xorq %rax, %rax          # g = 0
.Lloop_g:
    cmpq %rdi, %rax
    jge .Lrestore

    leaq (%rsi,%rax,8), %rcx # v = a + g

    movq  0(%rcx), %r8
    movq  8(%rcx), %r9
    movq  16(%rcx), %r10
    movq  24(%rcx), %r11
    movq  32(%rcx), %r12
    movq  40(%rcx), %r13
    movq  48(%rcx), %r14
    movq  56(%rcx), %r15

    # {0,1}
    movq %r8, %rbx
    cmpq %r9, %rbx
    jle 1f
    movq %r9, %r8
    movq %rbx, %r9
1:
    # {2,3}
    movq %r10, %rbx
    cmpq %r11, %rbx
    jle 2f
    movq %r11, %r10
    movq %rbx, %r11
2:
    # {4,5}
    movq %r12, %rbx
    cmpq %r13, %rbx
    jle 3f
    movq %r13, %r12
    movq %rbx, %r13
3:
    # {6,7}
    movq %r14, %rbx
    cmpq %r15, %rbx
    jle 4f
    movq %r15, %r14
    movq %rbx, %r15
4:
    # {0,2}
    movq %r8, %rbx
    cmpq %r10, %rbx
    jle 5f
    movq %r10, %r8
    movq %rbx, %r10
5:
    # {1,3}
    movq %r9, %rbx
    cmpq %r11, %rbx
    jle 6f
    movq %r11, %r9
    movq %rbx, %r11
6:
    # {4,6}
    movq %r12, %rbx
    cmpq %r14, %rbx
    jle 7f
    movq %r14, %r12
    movq %rbx, %r14
7:
    # {5,7}
    movq %r13, %rbx
    cmpq %r15, %rbx
    jle 8f
    movq %r15, %r13
    movq %rbx, %r15
8:
    # {1,2}
    movq %r9, %rbx
    cmpq %r10, %rbx
    jle 9f
    movq %r10, %r9
    movq %rbx, %r10
9:
    # {5,6}
    movq %r13, %rbx
    cmpq %r14, %rbx
    jle 10f
    movq %r14, %r13
    movq %rbx, %r14
10:
    # {0,4}
    movq %r8, %rbx
    cmpq %r12, %rbx
    jle 11f
    movq %r12, %r8
    movq %rbx, %r12
11:
    # {3,7}
    movq %r11, %rbx
    cmpq %r15, %rbx
    jle 12f
    movq %r15, %r11
    movq %rbx, %r15
12:
    # {1,5}
    movq %r9, %rbx
    cmpq %r13, %rbx
    jle 13f
    movq %r13, %r9
    movq %rbx, %r13
13:
    # {2,6}
    movq %r10, %rbx
    cmpq %r14, %rbx
    jle 14f
    movq %r14, %r10
    movq %rbx, %r14
14:
    # {1,4}
    movq %r9, %rbx
    cmpq %r12, %rbx
    jle 15f
    movq %r12, %r9
    movq %rbx, %r12
15:
    # {3,6}
    movq %r11, %rbx
    cmpq %r14, %rbx
    jle 16f
    movq %r14, %r11
    movq %rbx, %r14
16:
    # {2,4}
    movq %r10, %rbx
    cmpq %r12, %rbx
    jle 17f
    movq %r12, %r10
    movq %rbx, %r12
17:
    # {3,5}
    movq %r11, %rbx
    cmpq %r13, %rbx
    jle 18f
    movq %r13, %r11
    movq %rbx, %r13
18:
    # {3,4}
    movq %r11, %rbx
    cmpq %r12, %rbx
    jle 19f
    movq %r12, %r11
    movq %rbx, %r12
19:

    movq %r8, 0(%rcx)
    movq %r9, 8(%rcx)
    movq %r10, 16(%rcx)
    movq %r11, 24(%rcx)
    movq %r12, 32(%rcx)
    movq %r13, 40(%rcx)
    movq %r14, 48(%rcx)
    movq %r15, 56(%rcx)

    addq $8, %rax
    jmp .Lloop_g

.Lrestore:
    popq %rbx
    popq %r15
    popq %r14
    popq %r13
    popq %r12

.Ldone:
    ret

.size sort8, .-sort8
