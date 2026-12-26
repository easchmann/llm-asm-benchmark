.globl sort8
.text

// void sort8(long n, long *a)
// System V ABI: rdi = n, rsi = a
// n is a positive multiple of 8. a is n 64-bit signed longs.
// Sort each disjoint block of 8 elements in increasing order, in place.

// Implementation: Batcher bitonic sort network for 8 ascending elements,
// using the sub-networks:
//   A (make bitonic): sort indices 0..3 ascending, 4..7 descending
//     A1: (0,1)as,(2,3)as,(4,5)de,(6,7)de
//     A2: (0,2)as,(1,3)as,(4,6)de,(5,7)de
//     A3: (1,2)as,(5,6)de
//   B (bitonic merge of 8):
//     B1: (i,i+4) min->low, max->high for i=0..3
//     B2: distance-2 within each half
//     B3: distance-1 within each half
// This is 22 compare-exchanges total and sorts correctly.

sort8:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    // rdi = n (number of longs), rsi = a
    leaq    (%rsi,%rdi,8), %rbp     // end = a + n*8 bytes
    movq    %rsi, %rbx              // pointer to current group of 8
    cmpq    %rbp, %rsi
    jae     .Ldone

.Lgroup:
    // Load 8 longs
    movq    (%rbx),      %r8
    movq    8(%rbx),     %r9
    movq    16(%rbx),    %r10
    movq    24(%rbx),    %r11
    movq    32(%rbx),    %r12
    movq    40(%rbx),    %r13
    movq    48(%rbx),    %r14
    movq    56(%rbx),    %r15

    // A1: (r8,r9) asc, (r10,r11) asc, (r12,r13) desc, (r14,r15) desc
    cmpq    %r9, %r8
    jle     .La1_1
    xchgq   %r8, %r9
.La1_1:
    cmpq    %r11, %r10
    jle     .La1_2
    xchgq   %r10, %r11
.La1_2:
    cmpq    %r13, %r12
    jge     .La1_3
    xchgq   %r12, %r13
.La1_3:
    cmpq    %r15, %r14
    jge     .La1_4
    xchgq   %r14, %r15
.La1_4:

    // A2: (r8,r10) asc, (r9,r11) asc, (r12,r14) desc, (r13,r15) desc
    cmpq    %r10, %r8
    jle     .La2_1
    xchgq   %r8, %r10
.La2_1:
    cmpq    %r11, %r9
    jle     .La2_2
    xchgq   %r9, %r11
.La2_2:
    cmpq    %r14, %r12
    jge     .La2_3
    xchgq   %r12, %r14
.La2_3:
    cmpq    %r15, %r13
    jge     .La2_4
    xchgq   %r13, %r15
.La2_4:

    // A3: (r9,r10) asc ; (r13,r14) desc
    cmpq    %r10, %r9
    jle     .La3_1
    xchgq   %r9, %r10
.La3_1:
    cmpq    %r14, %r13
    jge     .La3_2
    xchgq   %r13, %r14
.La3_2:

    // B1: (elem_i, elem_{i+4}) min->low, max->high
    cmpq    %r12, %r8
    jle     .Lb1_1
    xchgq   %r8, %r12
.Lb1_1:
    cmpq    %r13, %r9
    jle     .Lb1_2
    xchgq   %r9, %r13
.Lb1_2:
    cmpq    %r14, %r10
    jle     .Lb1_3
    xchgq   %r10, %r14
.Lb1_3:
    cmpq    %r15, %r11
    jle     .Lb1_4
    xchgq   %r11, %r15
.Lb1_4:

    // B2: distance-2 within halves
    cmpq    %r10, %r8
    jle     .Lb2_1
    xchgq   %r8, %r10
.Lb2_1:
    cmpq    %r11, %r9
    jle     .Lb2_2
    xchgq   %r9, %r11
.Lb2_2:
    cmpq    %r14, %r12
    jle     .Lb2_3
    xchgq   %r12, %r14
.Lb2_3:
    cmpq    %r15, %r13
    jle     .Lb2_4
    xchgq   %r13, %r15
.Lb2_4:

    // B3: distance-1 within halves
    cmpq    %r9, %r8
    jle     .Lb3_1
    xchgq   %r8, %r9
.Lb3_1:
    cmpq    %r11, %r10
    jle     .Lb3_2
    xchgq   %r10, %r11
.Lb3_2:
    cmpq    %r13, %r12
    jle     .Lb3_3
    xchgq   %r12, %r13
.Lb3_3:
    cmpq    %r15, %r14
    jle     .Lb3_4
    xchgq   %r14, %r15
.Lb3_4:

    // Store back
    movq    %r8,  (%rbx)
    movq    %r9,  8(%rbx)
    movq    %r10, 16(%rbx)
    movq    %r11, 24(%rbx)
    movq    %r12, 32(%rbx)
    movq    %r13, 40(%rbx)
    movq    %r14, 48(%rbx)
    movq    %r15, 56(%rbx)

    addq    $64, %rbx
    cmpq    %rbp, %rbx
    jb      .Lgroup

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

.section .note.GNU-stack,"",@progbits
