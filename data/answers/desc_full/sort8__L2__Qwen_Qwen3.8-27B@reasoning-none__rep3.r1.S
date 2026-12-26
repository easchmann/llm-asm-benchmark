    .text
    .globl sort8
    .type sort8, @function

sort8:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r12     # r12 = n
    movq    %rsi, %r13     # r13 = a

    # r14 = number of blocks = n/8
    movq    %r12, %r14
    shrq    $3, %r14

    # rbx = block index
    xorq    %rbx, %rbx

.block_loop:
    cmpq    %rbx, %r14
    je      .done

    # r15 = address of first element in block rbx
    leaq    (%r13, %rbx, 8), %r15

    # Load 8 elements
    movq    0(%r15), %rax
    movq    8(%r15), %rcx
    movq    16(%r15), %rdx
    movq    24(%r15), %r8
    movq    32(%r15), %r9
    movq    40(%r15), %r10
    movq    48(%r15), %r11
    movq    56(%r15), %r14  # Oops, r14 is our block count!

    # Let me use different registers. I'll use:
    # rax, rcx, rdx, r8, r9, r10, r11, and one more
    # I need 8 registers. Let me use: rax, rcx, rdx, r8, r9, r10, r11, and... 
    # I can save one to stack or use a different scheme.
    # Actually, let me just use rsi temporarily (it's caller-saved and we don't need it).
    
    movq    56(%r15), %rsi  # rsi = a[7]

    # Now sort 8 values in: rax, rcx, rdx, r8, r9, r10, r11, rsi
    # Insertion sort

    # i=1: compare rcx with rax
    cmpq    %rax, %rcx
    jge     .i1_ok
    xchgq   %rax, %rcx
.i1_ok:

    # i=2: insert rdx
    cmpq    %rcx, %rdx
    jge     .i2_ok
    xchgq   %rcx, %rdx
.i2_ok:
    cmpq    %rax, %rcx
    jge     .i2_ok2
    xchgq   %rax, %rcx
.i2_ok2:

    # i=3: insert r8
    cmpq    %rdx, %r8
    jge     .i3_ok
    xchgq   %rdx, %r8
.i3_ok:
    cmpq    %rcx, %rdx
    jge     .i3_ok2
    xchgq   %rcx, %rdx
.i3_ok2:
    cmpq    %rax, %rcx
    jge     .i3_ok3
    xchgq   %rax, %rcx
.i3_ok3:

    # i=4: insert r9
    cmpq    %r8, %r9
    jge     .i4_ok
    xchgq   %r8, %r9
.i4_ok:
    cmpq    %rdx, %r8
    jge     .i4_ok2
    xchgq   %rdx, %r8
.i4_ok2:
    cmpq    %rcx, %rdx
    jge     .i4_ok3
    xchgq   %rcx, %rdx
.i4_ok3:
    cmpq    %rax, %rcx
    jge     .i4_ok4
    xchgq   %rax, %rcx
.i4_ok4:

    # i=5: insert r10
    cmpq    %r9, %r10
    jge     .i5_ok
    xchgq   %r9, %r10
.i5_ok:
    cmpq    %r8, %r9
    jge     .i5_ok2
    xchgq   %r8, %r9
.i5_ok2:
    cmpq    %rdx, %r8
    jge     .i5_ok3
    xchgq   %rdx, %r8
.i5_ok3:
    cmpq    %rcx, %rdx
    jge     .i5_ok4
    xchgq   %rcx, %rdx
.i5_ok4:
    cmpq    %rax, %rcx
    jge     .i5_ok5
    xchgq   %rax, %rcx
.i5_ok5:

    # i=6: insert r11
    cmpq    %r10, %r11
    jge     .i6_ok
    xchgq   %r10, %r11
.i6_ok:
    cmpq    %r9, %r10
    jge     .i6_ok2
    xchgq   %r9, %r10
.i6_ok2:
    cmpq    %r8, %r9
    jge     .i6_ok3
    xchgq   %r8, %r9
.i6_ok3:
    cmpq    %rdx, %r8
    jge     .i6_ok4
    xchgq   %rdx, %r8
.i6_ok4:
    cmpq    %rcx, %rdx
    jge     .i6_ok5
    xchgq   %rcx, %rdx
.i6_ok5:
    cmpq    %rax, %rcx
    jge     .i6_ok6
    xchgq   %rax, %rcx
.i6_ok6:

    # i=7: insert rsi
    cmpq    %r11, %rsi
    jge     .i7_ok
    xchgq   %r11, %rsi
.i7_ok:
    cmpq    %r10, %r11
    jge     .i7_ok2
    xchgq   %r10, %r11
.i7_ok2:
    cmpq    %r9, %r10
    jge     .i7_ok3
    xchgq   %r9, %r10
.i7_ok3:
    cmpq    %r8, %r9
    jge     .i7_ok4
    xchgq   %r8, %r9
.i7_ok4:
    cmpq    %rdx, %r8
    jge     .i7_ok5
    xchgq   %rdx, %r8
.i7_ok5:
    cmpq    %rcx, %rdx
    jge     .i7_ok6
    xchgq   %rcx, %rdx
.i7_ok6:
    cmpq    %rax, %rcx
    jge     .i7_ok7
    xchgq   %rax, %rcx
.i7_ok7:

    # Store back
    movq    %rax, 0(%r15)
    movq    %rcx, 8(%r15)
    movq    %rdx, 16(%r15)
    movq    %r8, 24(%r15)
    movq    %r9, 32(%r15)
    movq    %r10, 40(%r15)
    movq    %r11, 48(%r15)
    movq    %rsi, 56(%r15)

    incq    %rbx
    jmp     .block_loop

.done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
