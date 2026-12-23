/* sort8: sort each group of 8 consecutive signed 64-bit integers in place.
 *
 * void sort8(long n, long *a);   n is a positive multiple of 8.
 *
 * Each group is sorted with the 19-comparator, depth-6 sorting network for
 * 8 inputs. Each compare-exchange is branchless (cmp + two cmovg), so the
 * running time does not depend on the data.
 *
 * Register use:
 *   r8..r11, rbx, r12, r13, r14 : the 8 group values
 *   rax                         : temporary for compare-exchange
 *   rsi                         : current group pointer
 *   rcx                         : end pointer (a + n)
 *   rdi                         : n (not modified)
 * rbx, r12, r13, r14 are callee-saved and are preserved.
 */

        .text

/* CE x, y : compare-exchange so that x = min(x,y) and y = max(x,y), signed. */
        .macro CE x, y
        mov     %\x, %rax          /* rax = x (old)                    */
        cmp     %\y, %\x           /* flags from x - y                 */
        cmovg   %\y, %\x           /* if x > y: x = y  (x = min)       */
        cmovg   %rax, %\y          /* if x > y: y = old x (y = max)    */
        .endm

        .globl  sort8
        .type   sort8, @function
sort8:
        test    %rdi, %rdi
        jle     .Ldone

        push    %rbx
        push    %r12
        push    %r13
        push    %r14

        lea     (%rsi,%rdi,8), %rcx     /* end = a + n */

.Lloop:
        mov     0(%rsi),  %r8
        mov     8(%rsi),  %r9
        mov     16(%rsi), %r10
        mov     24(%rsi), %r11
        mov     32(%rsi), %rbx
        mov     40(%rsi), %r12
        mov     48(%rsi), %r13
        mov     56(%rsi), %r14

        /* layer 1 */
        CE      r8,  r10           /* (0,2) */
        CE      r9,  r11           /* (1,3) */
        CE      rbx, r13           /* (4,6) */
        CE      r12, r14           /* (5,7) */

        /* layer 2 */
        CE      r8,  rbx           /* (0,4) */
        CE      r9,  r12           /* (1,5) */
        CE      r10, r13           /* (2,6) */
        CE      r11, r14           /* (3,7) */

        /* layer 3 */
        CE      r8,  r9            /* (0,1) */
        CE      r10, r11           /* (2,3) */
        CE      rbx, r12           /* (4,5) */
        CE      r13, r14           /* (6,7) */

        /* layer 4 */
        CE      r10, rbx           /* (2,4) */
        CE      r11, r12           /* (3,5) */

        /* layer 5 */
        CE      r9,  rbx           /* (1,4) */
        CE      r11, r13           /* (3,6) */

        /* layer 6 */
        CE      r9,  r10           /* (1,2) */
        CE      r11, rbx           /* (3,4) */
        CE      r12, r13           /* (5,6) */

        mov     %r8,  0(%rsi)
        mov     %r9,  8(%rsi)
        mov     %r10, 16(%rsi)
        mov     %r11, 24(%rsi)
        mov     %rbx, 32(%rsi)
        mov     %r12, 40(%rsi)
        mov     %r13, 48(%rsi)
        mov     %r14, 56(%rsi)

        add     $64, %rsi
        cmp     %rcx, %rsi
        jb      .Lloop

        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx

.Ldone:
        ret

        .size   sort8, .-sort8

        .section .note.GNU-stack,"",@progbits
