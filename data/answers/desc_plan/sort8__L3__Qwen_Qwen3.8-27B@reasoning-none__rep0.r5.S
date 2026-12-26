    .text
    .globl sort8

sort8:
    # rdi = n (positive multiple of 8)
    # rsi = a (pointer to array of long)

    testq %rdi, %rdi
    je .done

    movq %rdi, %r12      # r12 = n
    movq %rsi, %r13      # r13 = a (base pointer)
    movq $0, %r14        # r14 = current element index (loop counter)

.loop:
    cmpq %r12, %r14
    jge .exit

    leaq (%r13, %r14, 8), %rbx   # rbx = &a[r14]

    # Load 8 elements into registers:
    # v0=rax, v1=rcx, v2=r8, v3=r9, v4=r10, v5=r11, v6=rdx, v7=r15
    movq 0*8(%rbx), %rax
    movq 1*8(%rbx), %rcx
    movq 2*8(%rbx), %r8
    movq 3*8(%rbx), %r9
    movq 4*8(%rbx), %r10
    movq 5*8(%rbx), %r11
    movq 6*8(%rbx), %rdx
    movq 7*8(%rbx), %r15

    # Sorting network for 8 elements:
    # (0,4), (1,5), (2,6), (3,7)
    cmpq %r10, %rax
    jle 1001f
    xchgq %rax, %r10
1001:
    cmpq %r11, %rcx
    jle 1002f
    xchgq %rcx, %r11
1002:
    cmpq %rdx, %r8
    jle 1003f
    xchgq %r8, %rdx
1003:
    cmpq %r15, %r9
    jle 1004f
    xchgq %r9, %r15
1004:
    # (0,2), (1,3), (4,6), (5,7)
    cmpq %r8, %rax
    jle 1005f
    xchgq %rax, %r8
1005:
    cmpq %r9, %rcx
    jle 1006f
    xchgq %rcx, %r9
1006:
    cmpq %rdx, %r10
    jle 1007f
    xchgq %r10, %rdx
1007:
    cmpq %r15, %r11
    jle 1008f
    xchgq %r11, %r15
1008:
    # (0,1), (2,3), (4,5), (6,7)
    cmpq %rcx, %rax
    jle 1009f
    xchgq %rax, %rcx
1009:
    cmpq %r9, %r8
    jle 1010f
    xchgq %r8, %r9
1010:
    cmpq %r11, %r10
    jle 1011f
    xchgq %r10, %r11
1011:
    cmpq %r15, %rdx
    jle 1012f
    xchgq %rdx, %r15
1012:
    # (2,4), (3,5)
    cmpq %r10, %r8
    jle 1013f
    xchgq %r8, %r10
1013:
    cmpq %r11, %r9
    jle 1014f
    xchgq %r9, %r11
1014:
    # (1,4), (3,6)
    cmpq %r10, %rcx
    jle 1015f
    xchgq %rcx, %r10
1015:
    cmpq %rdx, %r9
    jle 1016f
    xchgq %r9, %rdx
1016:
    # (1,2), (4,6)
    cmpq %r8, %rcx
    jle 1017f
    xchgq %rcx, %r8
1017:
    cmpq %rdx, %r10
    jle 1018f
    xchgq %r10, %rdx
1018:
    # (3,4), (5,6)
    cmpq %r10, %r9
    jle 1019f
    xchgq %r9, %r10
1019:
    cmpq %rdx, %r11
    jle 1020f
    xchgq %r11, %rdx
1020:
    # (1,3), (4,5)
    cmpq %r9, %rcx
    jle 1021f
    xchgq %rcx, %r9
1021:
    cmpq %r11, %r10
    jle 1022f
    xchgq %r10, %r11
1022:
    # (2,3), (5,6)
    cmpq %r9, %r8
    jle 1023f
    xchgq %r8, %r9
1023:
    cmpq %rdx, %r11
    jle 1024f
    xchgq %r11, %rdx
1024:

    # Store results back
    movq %rax, 0*8(%rbx)
    movq %rcx, 1*8(%rbx)
    movq %r8,  2*8(%rbx)
    movq %r9,  3*8(%rbx)
    movq %r10, 4*8(%rbx)
    movq %r11, 5*8(%rbx)
    movq %rdx, 6*8(%rbx)
    movq %r15, 7*8(%rbx)

    addq $8, %r14
    jmp .loop

.exit:
    ret

.done:
    ret

    .section .note.GNU-stack,"",@progbits
