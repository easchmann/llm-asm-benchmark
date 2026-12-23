/*
 * void sort8(long n, long *a);
 *
 * n is a positive multiple of 8.  For every group g of 8 consecutive
 * elements a[8g .. 8g+7] the values are rearranged into ascending order,
 * independently of all other groups.
 *
 * Implementation: 8 values of one group are kept in 8 general purpose
 * registers and sorted with Batcher's 19-comparator odd-even merge network
 * (branchless, using cmov).  The register mapping is
 *
 *      %rax=a[0]  %rcx=a[1]  %rdx=a[2]  %rbx=a[3]
 *      %r8=a[4]   %r9=a[5]   %r10=a[6]  %r11=a[7]   %r12 = scratch
 *
 * Every comparator (i,j) sorts its two registers, i.e. after it the
 * register holding a[i] contains the smaller value and the register
 * holding a[j] the larger one:
 *
 *      mov   dst_i, tmp          ; save value of a[i]
 *      cmp   dst_j, dst_i        ; flags = a[i] - a[j]
 *      cmovg dst_j, dst_i        ; a[i] = min
 *      cmovg tmp,   dst_j        ; a[j] = max   (max is the saved a[i])
 */

        .text
        .globl  sort8
        .type   sort8,@function
        .p2align 4
sort8:
        pushq   %rbx
        pushq   %r12

        shrq    $3, %rdi                # number of groups of 8
        testq   %rdi, %rdi
        jle     .Ldone

.Lloop:
        /* ---------------- load one group --------------------------------- */
        movq      0(%rsi), %rax         # v0 = a[0]
        movq      8(%rsi), %rcx         # v1 = a[1]
        movq     16(%rsi), %rdx         # v2 = a[2]
        movq     24(%rsi), %rbx         # v3 = a[3]
        movq     32(%rsi), %r8          # v4 = a[4]
        movq     40(%rsi), %r9          # v5 = a[5]
        movq     48(%rsi), %r10         # v6 = a[6]
        movq     56(%rsi), %r11         # v7 = a[7]

        /* ---------------- sort positions 0..3 ---------------------------- */
        /* (0,1) */
        movq    %rax, %r12
        cmpq    %rcx, %rax
        cmovg   %rcx, %rax
        cmovg   %r12, %rcx
        /* (2,3) */
        movq    %rdx, %r12
        cmpq    %rbx, %rdx
        cmovg   %rbx, %rdx
        cmovg   %r12, %rbx
        /* (0,2) */
        movq    %rax, %r12
        cmpq    %rdx, %rax
        cmovg   %rdx, %rax
        cmovg   %r12, %rdx
        /* (1,3) */
        movq    %rcx, %r12
        cmpq    %rbx, %rcx
        cmovg   %rbx, %rcx
        cmovg   %r12, %rbx
        /* (1,2) */
        movq    %rcx, %r12
        cmpq    %rdx, %rcx
        cmovg   %rdx, %rcx
        cmovg   %r12, %rdx

        /* ---------------- sort positions 4..7 ---------------------------- */
        /* (4,5) */
        movq    %r8, %r12
        cmpq    %r9, %r8
        cmovg   %r9, %r8
        cmovg   %r12, %r9
        /* (6,7) */
        movq    %r10, %r12
        cmpq    %r11, %r10
        cmovg   %r11, %r10
        cmovg   %r12, %r11
        /* (4,6) */
        movq    %r8, %r12
        cmpq    %r10, %r8
        cmovg   %r10, %r8
        cmovg   %r12, %r10
        /* (5,7) */
        movq    %r9, %r12
        cmpq    %r11, %r9
        cmovg   %r11, %r9
        cmovg   %r12, %r11
        /* (5,6) */
        movq    %r9, %r12
        cmpq    %r10, %r9
        cmovg   %r10, %r9
        cmovg   %r12, %r10

        /* ---------------- merge the two sorted halves -------------------- */
        /* (0,4) */
        movq    %rax, %r12
        cmpq    %r8, %rax
        cmovg   %r8, %rax
        cmovg   %r12, %r8
        /* (2,6) */
        movq    %rdx, %r12
        cmpq    %r10, %rdx
        cmovg   %r10, %rdx
        cmovg   %r12, %r10
        /* (2,4) */
        movq    %rdx, %r12
        cmpq    %r8, %rdx
        cmovg   %r8, %rdx
        cmovg   %r12, %r8
        /* (1,5) */
        movq    %rcx, %r12
        cmpq    %r9, %rcx
        cmovg   %r9, %rcx
        cmovg   %r12, %r9
        /* (3,7) */
        movq    %rbx, %r12
        cmpq    %r11, %rbx
        cmovg   %r11, %rbx
        cmovg   %r12, %r11
        /* (3,5) */
        movq    %rbx, %r12
        cmpq    %r9, %rbx
        cmovg   %r9, %rbx
        cmovg   %r12, %r9
        /* (1,2) */
        movq    %rcx, %r12
        cmpq    %rdx, %rcx
        cmovg   %rdx, %rcx
        cmovg   %r12, %rdx
        /* (3,4) */
        movq    %rbx, %r12
        cmpq    %r8, %rbx
        cmovg   %r8, %rbx
        cmovg   %r12, %r8
        /* (5,6) */
        movq    %r9, %r12
        cmpq    %r10, %r9
        cmovg   %r10, %r9
        cmovg   %r12, %r10

        /* ---------------- store the sorted group back --------------------- */
        movq    %rax,   0(%rsi)
        movq    %rcx,   8(%rsi)
        movq    %rdx,  16(%rsi)
        movq    %rbx,  24(%rsi)
        movq    %r8 ,  32(%rsi)
        movq    %r9 ,  40(%rsi)
        movq    %r10,  48(%rsi)
        movq    %r11,  56(%rsi)

        addq    $64, %rsi               # next group
        decq    %rdi
        jne     .Lloop

.Ldone:
        popq    %r12
        popq    %rbx
        ret
        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
