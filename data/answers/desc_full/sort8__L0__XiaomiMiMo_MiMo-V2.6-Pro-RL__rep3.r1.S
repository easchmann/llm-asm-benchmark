/*
 *  void sort8(long n, long *a)
 *
 *  Sorts every block of 8 consecutive 64-bit signed values of the array
 *  in place.  n is a positive multiple of 8.
 *
 *  Implementation: one block of 8 values is held in general purpose
 *  registers while the 19 comparators of the given Bose-Nelson network are
 *  executed in the exact order of the C listing.  Each comparator is a
 *  branchless conditional exchange:
 *
 *      tmp = va;  cmp vb, va;  cmovg vb, va;  cmovg tmp, vb
 *
 *  System V AMD64 ABI:  n = %rdi, a = %rsi.
 *  The callee-saved registers %r12..%r15 are used to hold the data, so they
 *  are saved on entry and restored before returning.  No external call is
 *  made.
 *
 *  Register map inside the loop body:
 *      %rsi  = current block pointer          %rdi  = remaining byte count
 *      %r8   = v[0]   %r9  = v[1]   %r10 = v[2]   %r11 = v[3]
 *      %r12  = v[4]   %r13 = v[5]   %r14 = v[6]   %r15 = v[7]
 *      %rax  = temporary for the exchange
 */

        .text
        .globl  sort8
        .type   sort8, @function
        .p2align 4
sort8:
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        test    %rdi, %rdi
        jle     .Ldone
        shl     $3, %rdi                /* byte length = 8 * n */

        .p2align 4
.Lgroup:
        mov     0(%rsi), %r8            /* v[0] */
        mov     8(%rsi), %r9            /* v[1] */
        mov     16(%rsi), %r10          /* v[2] */
        mov     24(%rsi), %r11          /* v[3] */
        mov     32(%rsi), %r12          /* v[4] */
        mov     40(%rsi), %r13          /* v[5] */
        mov     48(%rsi), %r14          /* v[6] */
        mov     56(%rsi), %r15          /* v[7] */

        /* NET[0] = (0,1) */
        mov     %r8, %rax
        cmp     %r9, %r8
        cmovg   %r9, %r8
        cmovg   %rax, %r9
        /* NET[1] = (2,3) */
        mov     %r10, %rax
        cmp     %r11, %r10
        cmovg   %r11, %r10
        cmovg   %rax, %r11
        /* NET[2] = (4,5) */
        mov     %r12, %rax
        cmp     %r13, %r12
        cmovg   %r13, %r12
        cmovg   %rax, %r13
        /* NET[3] = (6,7) */
        mov     %r14, %rax
        cmp     %r15, %r14
        cmovg   %r15, %r14
        cmovg   %rax, %r15
        /* NET[4] = (0,2) */
        mov     %r8, %rax
        cmp     %r10, %r8
        cmovg   %r10, %r8
        cmovg   %rax, %r10
        /* NET[5] = (1,3) */
        mov     %r9, %rax
        cmp     %r11, %r9
        cmovg   %r11, %r9
        cmovg   %rax, %r11
        /* NET[6] = (4,6) */
        mov     %r12, %rax
        cmp     %r14, %r12
        cmovg   %r14, %r12
        cmovg   %rax, %r14
        /* NET[7] = (5,7) */
        mov     %r13, %rax
        cmp     %r15, %r13
        cmovg   %r15, %r13
        cmovg   %rax, %r15
        /* NET[8] = (1,2) */
        mov     %r9, %rax
        cmp     %r10, %r9
        cmovg   %r10, %r9
        cmovg   %rax, %r10
        /* NET[9] = (5,6) */
        mov     %r13, %rax
        cmp     %r14, %r13
        cmovg   %r14, %r13
        cmovg   %rax, %r14
        /* NET[10] = (0,4) */
        mov     %r8, %rax
        cmp     %r12, %r8
        cmovg   %r12, %r8
        cmovg   %rax, %r12
        /* NET[11] = (3,7) */
        mov     %r11, %rax
        cmp     %r15, %r11
        cmovg   %r15, %r11
        cmovg   %rax, %r15
        /* NET[12] = (1,5) */
        mov     %r9, %rax
        cmp     %r13, %r9
        cmovg   %r13, %r9
        cmovg   %rax, %r13
        /* NET[13] = (2,6) */
        mov     %r10, %rax
        cmp     %r14, %r10
        cmovg   %r14, %r10
        cmovg   %rax, %r14
        /* NET[14] = (1,4) */
        mov     %r9, %rax
        cmp     %r12, %r9
        cmovg   %r12, %r9
        cmovg   %rax, %r12
        /* NET[15] = (3,6) */
        mov     %r11, %rax
        cmp     %r14, %r11
        cmovg   %r14, %r11
        cmovg   %rax, %r14
        /* NET[16] = (2,4) */
        mov     %r10, %rax
        cmp     %r12, %r10
        cmovg   %r12, %r10
        cmovg   %rax, %r12
        /* NET[17] = (3,5) */
        mov     %r11, %rax
        cmp     %r13, %r11
        cmovg   %r13, %r11
        cmovg   %rax, %r13
        /* NET[18] = (3,4) */
        mov     %r11, %rax
        cmp     %r12, %r11
        cmovg   %r12, %r11
        cmovg   %rax, %r12

        mov     %r8, 0(%rsi)            /* v[0] */
        mov     %r9, 8(%rsi)            /* v[1] */
        mov     %r10, 16(%rsi)          /* v[2] */
        mov     %r11, 24(%rsi)          /* v[3] */
        mov     %r12, 32(%rsi)          /* v[4] */
        mov     %r13, 40(%rsi)          /* v[5] */
        mov     %r14, 48(%rsi)          /* v[6] */
        mov     %r15, 56(%rsi)          /* v[7] */

        add     $64, %rsi
        sub     $64, %rdi
        jne     .Lgroup

.Ldone:
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        ret
        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
