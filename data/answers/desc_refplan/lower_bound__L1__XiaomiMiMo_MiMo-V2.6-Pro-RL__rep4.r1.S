/* x86-64 GNU assembler, AT&T syntax, System V AMD64 ABI

   void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);

   Entry state (System V AMD64):
       rdi = n          rsi = sorted        rdx = q
       rcx = keys       r8  = idx

   For every query t in 0 .. q-1:
       idx[t] = smallest i in 0 .. n with (i == n || sorted[i] >= keys[t])
   Elements are signed longs, so all value comparisons are signed.

   Convention used in the code:
       rdx = number of keys still to process
       rcx = pointer to the current key, advanced by 8 after each query
       r8  = pointer to the current output slot, advanced by 8 after each query
       rdi = n (never changed)   rsi = sorted (never changed)
       r10 = current key         r11 = lo            rax = hi            r9 = mid

   Only caller-saved registers are used (rdi, rsi, rdx, rcx, r8, r9, r10, r11, rax),
   so no registers are preserved and no stack frame is created.  No other function
   is called.  Only sorted[0 .. n-1] is ever read (mid < hi <= n).

   Note: this file is preprocessed (it is a ".S" file), therefore "$" and "#"
   lines would be eaten by the C preprocessor; all comments are C style.
*/

        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:

        testq   %rdx, %rdx              /* nothing to do if q == 0        */
        jle     .Ldone                  /* (q >= 1 is guaranteed anyway)  */

        .p2align 4
.Lnext_key:
        movq    (%rcx), %r10            /* r10 = keys[t]                  */
        xorl    %r11d, %r11d            /* lo = 0                          */
        movq    %rdi, %rax              /* hi = n                          */
        jmp     .Lcheck

        .p2align 4
.Lbody:
        /* mid = lo + ((hi - lo) >> 1);  hi >= lo, so the shift is exact.
           Result: 0 <= mid < hi <= n  (sorted[mid] is always in range).    */
        movq    %rax, %r9
        subq    %r11, %r9
        shrq    %r9                     /* (hi - lo) / 2                   */
        addq    %r11, %r9               /* r9 = mid                        */

        /* signed compare: sorted[mid] ? key
           sorted[mid] >= key  ->  hi = mid        (answer is at or left of mid)
           sorted[mid] <  key  ->  lo = mid + 1    (answer is right of mid)     */
        cmpq    %r10, (%rsi,%r9,8)      /* sets flags for sorted[mid] - key */
        jge     .Lgo_left               /* sorted[mid] >= key              */
        leaq    1(%r9), %r11            /* lo = mid + 1                    */
        jmp     .Lcheck

.Lgo_left:
        movq    %r9, %rax               /* hi = mid                        */

.Lcheck:
        cmpq    %rax, %r11              /* lo ? hi                         */
        jb      .Lbody                  /* unsigned: 0 <= lo <= hi <= n    */

        /* key larger than every element: lo ends at n (allowed result)      */
        movq    %r11, (%r8)             /* idx[t] = lo                     */
        addq    $8, %rcx                /* next key                        */
        addq    $8, %r8                 /* next output slot                */
        decq    %rdx                    /* one query done                  */
        jnz     .Lnext_key

.Ldone:
        ret

        .size   lower_bound, .-lower_bound

        .section .note.GNU-stack,"",@progbits
