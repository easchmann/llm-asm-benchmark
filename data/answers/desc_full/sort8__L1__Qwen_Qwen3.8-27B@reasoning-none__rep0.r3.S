	.text
	.globl sort8
	.type sort8, @function

sort8:
    # rdi = n, rsi = a
    # n is positive multiple of 8

    # Save callee-saved registers
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    movq %rsi, %r12          # r12 = a
    movq %rdi, %r14          # r14 = n
    shrq $3, %r14            # r14 = n/8 = number of groups
    movq $0, %r15            # r15 = group index (loop counter)

    testq %r14, %r14
    jle .sort8_done

.sort8_loop:
    # r13 = base of current group = a + r15*64
    movq %r15, %r13
    salq $6, %r13            # r13 = r15 * 64
    addq %r12, %r13          # r13 = a + r15*64

    # Load 8 values
    movq 0(%r13), %rax
    movq 8(%r13), %rbx
    movq 16(%r13), %rcx
    movq 24(%r13), %rdx
    movq 32(%r13), %r8
    movq 40(%r13), %r9
    movq 48(%r13), %r10
    movq 56(%r13), %r11

    # Sorting network for 8 elements (bitonic sort)
    # Step 1: size 2, ascending: (0,1),(2,3),(4,5),(6,7)
    # Sort (0,1): ensure a[0] <= a[1]
    cmpq %rbx, %rax          # if a[0] > a[1]
    jbe .ce1_skip
    xchgq %rax, %rbx
.ce1_skip:
    # Sort (2,3): ensure a[2] <= a[3]
    cmpq %rdx, %rcx
    jbe .ce2_skip
    xchgq %rcx, %rdx
.ce2_skip:
    # Sort (4,5): ensure a[4] <= a[5]
    cmpq %r9, %r8
    jbe .ce3_skip
    xchgq %r8, %r9
.ce3_skip:
    # Sort (6,7): ensure a[6] <= a[7]
    cmpq %r11, %r10
    jbe .ce4_skip
    xchgq %r10, %r11
.ce4_skip:

    # Step 2: size 4, ascending: (0,2),(1,3),(4,6),(5,7)
    # Sort (0,2): ensure a[0] <= a[2]
    cmpq %rcx, %rax
    jbe .ce5_skip
    xchgq %rax, %rcx
.ce5_skip:
    # Sort (1,3): ensure a[1] <= a[3]
    cmpq %rdx, %rbx
    jbe .ce6_skip
    xchgq %rbx, %rdx
.ce6_skip:
    # Sort (4,6): ensure a[4] <= a[6]
    cmpq %r10, %r8
    jbe .ce7_skip
    xchgq %r8, %r10
.ce7_skip:
    # Sort (5,7): ensure a[5] <= a[7]
    cmpq %r11, %r9
    jbe .ce8_skip
    xchgq %r9, %r11
.ce8_skip:

    # Step 3: size 4, descending: (0,3),(1,2),(4,7),(5,6)
    # Sort (0,3) descending: ensure a[0] >= a[3]
    cmpq %rdx, %rax
    jae .ce9_skip
    xchgq %rax, %rdx
.ce9_skip:
    # Sort (1,2) descending: ensure a[1] >= a[2]
    cmpq %rcx, %rbx
    jae .ce10_skip
    xchgq %rbx, %rcx
.ce10_skip:
    # Sort (4,7) descending: ensure a[4] >= a[7]
    cmpq %r11, %r8
    jae .ce11_skip
    xchgq %r8, %r11
.ce11_skip:
    # Sort (5,6) descending: ensure a[5] >= a[6]
    cmpq %r10, %r9
    jae .ce12_skip
    xchgq %r9, %r10
.ce12_skip:

    # Step 4: size 8, ascending: (0,4),(1,5),(2,6),(3,7)
    # Sort (0,4): ensure a[0] <= a[4]
    cmpq %r8, %rax
    jbe .ce13_skip
    xchgq %rax, %r8
.ce13_skip:
    # Sort (1,5): ensure a[1] <= a[5]
    cmpq %r9, %rbx
    jbe .ce14_skip
    xchgq %rbx, %r9
.ce14_skip:
    # Sort (2,6): ensure a[2] <= a[6]
    cmpq %r10, %rcx
    jbe .ce15_skip
    xchgq %rcx, %r10
.ce15_skip:
    # Sort (3,7): ensure a[3] <= a[7]
    cmpq %r11, %rdx
    jbe .ce16_skip
    xchgq %rdx, %r11
.ce16_skip:

    # Store back
    movq %rax, 0(%r13)
    movq %rbx, 8(%r13)
    movq %rcx, 16(%r13)
    movq %rdx, 24(%r13)
    movq %r8, 32(%r13)
    movq %r9, 40(%r13)
    movq %r10, 48(%r13)
    movq %r11, 56(%r13)

    incq %r15
    cmpq %r15, %r14
    jl .sort8_loop

.sort8_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    ret

.size sort8, .-sort8
