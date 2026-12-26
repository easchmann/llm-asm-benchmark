    .text
    .globl sort8

sort8:
    # rdi = n (positive multiple of 8)
    # rsi = a (pointer to array of long)

    testq $0, %rdi
    jle .done

    # Use callee-saved registers to preserve state
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14

    movq %rdi, %r12      # r12 = n (number of elements)
    movq %rsi, %r13      # r13 = a (base pointer)
    movq $0, %r14        # r14 = element index within the array

.loop:
    cmpq %r12, %r14
    jge .exit

    # Compute base pointer for current group: rbx = a + r14*8
    leaq (%r13, %r14, 8), %rbx

    # Sorting network for 8 elements using comparators
    # Each comparator: if a[i] > a[j], swap values at byte offsets i*8 and j*8

    # (0,4)
    movq (%rbx), %rax
    movq 32(%rbx), %rcx
    cmpq %rcx, %rax
    jle 101f
    movq %rcx, (%rbx)
    movq %rax, 32(%rbx)
101:
    # (1,5)
    movq 8(%rbx), %rax
    movq 40(%rbx), %rcx
    cmpq %rcx, %rax
    jle 102f
    movq %rcx, 8(%rbx)
    movq %rax, 40(%rbx)
102:
    # (2,6)
    movq 16(%rbx), %rax
    movq 48(%rbx), %rcx
    cmpq %rcx, %rax
    jle 103f
    movq %rcx, 16(%rbx)
    movq %rax, 48(%rbx)
103:
    # (3,7)
    movq 24(%rbx), %rax
    movq 56(%rbx), %rcx
    cmpq %rcx, %rax
    jle 104f
    movq %rcx, 24(%rbx)
    movq %rax, 56(%rbx)
104:
    # (0,2)
    movq (%rbx), %rax
    movq 16(%rbx), %rcx
    cmpq %rcx, %rax
    jle 105f
    movq %rcx, (%rbx)
    movq %rax, 16(%rbx)
105:
    # (1,3)
    movq 8(%rbx), %rax
    movq 24(%rbx), %rcx
    cmpq %rcx, %rax
    jle 106f
    movq %rcx, 8(%rbx)
    movq %rax, 24(%rbx)
106:
    # (4,6)
    movq 32(%rbx), %rax
    movq 48(%rbx), %rcx
    cmpq %rcx, %rax
    jle 107f
    movq %rcx, 32(%rbx)
    movq %rax, 48(%rbx)
107:
    # (5,7)
    movq 40(%rbx), %rax
    movq 56(%rbx), %rcx
    cmpq %rcx, %rax
    jle 108f
    movq %rcx, 40(%rbx)
    movq %rax, 56(%rbx)
108:
    # (0,1)
    movq (%rbx), %rax
    movq 8(%rbx), %rcx
    cmpq %rcx, %rax
    jle 109f
    movq %rcx, (%rbx)
    movq %rax, 8(%rbx)
109:
    # (2,3)
    movq 16(%rbx), %rax
    movq 24(%rbx), %rcx
    cmpq %rcx, %rax
    jle 110f
    movq %rcx, 16(%rbx)
    movq %rax, 24(%rbx)
110:
    # (4,5)
    movq 32(%rbx), %rax
    movq 40(%rbx), %rcx
    cmpq %rcx, %rax
    jle 111f
    movq %rcx, 32(%rbx)
    movq %rax, 40(%rbx)
111:
    # (6,7)
    movq 48(%rbx), %rax
    movq 56(%rbx), %rcx
    cmpq %rcx, %rax
    jle 112f
    movq %rcx, 48(%rbx)
    movq %rax, 56(%rbx)
112:
    # (2,4)
    movq 16(%rbx), %rax
    movq 32(%rbx), %rcx
    cmpq %rcx, %rax
    jle 113f
    movq %rcx, 16(%rbx)
    movq %rax, 32(%rbx)
113:
    # (3,5)
    movq 24(%rbx), %rax
    movq 40(%rbx), %rcx
    cmpq %rcx, %rax
    jle 114f
    movq %rcx, 24(%rbx)
    movq %rax, 40(%rbx)
114:
    # (1,4)
    movq 8(%rbx), %rax
    movq 32(%rbx), %rcx
    cmpq %rcx, %rax
    jle 115f
    movq %rcx, 8(%rbx)
    movq %rax, 32(%rbx)
115:
    # (3,6)
    movq 24(%rbx), %rax
    movq 48(%rbx), %rcx
    cmpq %rcx, %rax
    jle 116f
    movq %rcx, 24(%rbx)
    movq %rax, 48(%rbx)
116:
    # (1,2)
    movq 8(%rbx), %rax
    movq 16(%rbx), %rcx
    cmpq %rcx, %rax
    jle 117f
    movq %rcx, 8(%rbx)
    movq %rax, 16(%rbx)
117:
    # (4,6)
    movq 32(%rbx), %rax
    movq 48(%rbx), %rcx
    cmpq %rcx, %rax
    jle 118f
    movq %rcx, 32(%rbx)
    movq %rax, 48(%rbx)
118:
    # (3,4)
    movq 24(%rbx), %rax
    movq 32(%rbx), %rcx
    cmpq %rcx, %rax
    jle 119f
    movq %rcx, 24(%rbx)
    movq %rax, 32(%rbx)
119:
    # (5,6)
    movq 40(%rbx), %rax
    movq 48(%rbx), %rcx
    cmpq %rcx, %rax
    jle 120f
    movq %rcx, 40(%rbx)
    movq %rax, 48(%rbx)
120:
    # (1,3)
    movq 8(%rbx), %rax
    movq 24(%rbx), %rcx
    cmpq %rcx, %rax
    jle 121f
    movq %rcx, 8(%rbx)
    movq %rax, 24(%rbx)
121:
    # (4,5)
    movq 32(%rbx), %rax
    movq 40(%rbx), %rcx
    cmpq %rcx, %rax
    jle 122f
    movq %rcx, 32(%rbx)
    movq %rax, 40(%rbx)
122:
    # (2,3)
    movq 16(%rbx), %rax
    movq 24(%rbx), %rcx
    cmpq %rcx, %rax
    jle 123f
    movq %rcx, 16(%rbx)
    movq %rax, 24(%rbx)
123:
    # (5,6)
    movq 40(%rbx), %rax
    movq 48(%rbx), %rcx
    cmpq %rcx, %rax
    jle 124f
    movq %rcx, 40(%rbx)
    movq %rax, 48(%rbx)
124:
    # Advance to next group: 8 elements
    addq $8, %r14
    jmp .loop

.exit:
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

.done:
    ret

    .section .note.GNU-stack,"",@progbits
