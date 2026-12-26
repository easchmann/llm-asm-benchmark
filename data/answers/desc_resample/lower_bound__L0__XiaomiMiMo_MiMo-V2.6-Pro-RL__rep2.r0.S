/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 *   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * Algorithm (per query, branchless binary search):
 *      base = sorted                       (byte pointer)
 *      L    = n                            (window [base, base+L] contains the answer)
 *      while (L > 1) {
 *          half = L / 2;
 *          mid  = base + (half-1)          -> compare sorted[mid] < key
 *          if (sorted[mid] < key) base += half   else nothing
 *          L    -= half;
 *      }
 *      out  = ((base - sorted) / 8) + (sorted[base] < key ? 1 : 0);
 *
 * The "L" schedule depends only on n, so four independent queries can be
 * advanced in lock-step (different base registers, one shared L/half) – this
 * hides load/use latency inside the binary search.
 *
 * Register use:
 *   r15 = sorted pointer, r14 = keys pointer, r13 = idx pointer, r12 = remaining q
 *   [rsp] = 8*n (byte length of "sorted"), rbx = half*8 ("halfB"), rbp = scratch
 *   rax/rcx/rdx/rsi = base0..base3   r8..r11 = key0..key3   rdi = current L (bytes)
 */

        .text
        .globl  lower_bound
        .type   lower_bound, @function
lower_bound:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $8, %rsp

        shl     $3, %rdi            /* rdi = 8*n = byte length of sorted     */
        mov     %rdi, (%rsp)        /* keep the constant on the stack        */
        mov     %rsi, %r15          /* sorted                                */
        mov     %rcx, %r14          /* keys                                  */
        mov     %r8,  %r13          /* idx                                   */
        mov     %rdx, %r12          /* q                                     */

        /* ---- main loop: 4 queries at a time ------------------------------ */
.Lblock:
        cmp     $4, %r12
        jb      .Ltail

        mov     (%r14),   %r8
        mov     8(%r14),  %r9
        mov     16(%r14), %r10
        mov     24(%r14), %r11

        mov     %r15, %rax          /* base0 = sorted                        */
        mov     %r15, %rcx          /* base1                                 */
        mov     %r15, %rdx          /* base2                                 */
        mov     %r15, %rsi          /* base3                                 */
        mov     (%rsp), %rdi        /* L (bytes) = 8*n                       */

.Llv:
        cmp     $8, %rdi            /* L <= 1  -> search finished            */
        jbe     .Lfin

        mov     %rbx, %rdi
        shr     %rbx                /* half = L/2                            */
        and     $-8, %rbx           /* halfB = half*8                        */
        sub     %rbx, %rdi          /* L = L - half  (next window length)    */

        /* chain 0 */
        lea     (%rax,%rbx,1), %rbp
        cmpq    -8(%rax,%rbx,1), %r8     /* sorted[base + half - 1] < key ?   */
        cmovl   %rbp, %rax
        /* chain 1 */
        lea     (%rcx,%rbx,1), %rbp
        cmpq    -8(%rcx,%rbx,1), %r9
        cmovl   %rbp, %rcx
        /* chain 2 */
        lea     (%rdx,%rbx,1), %rbp
        cmpq    -8(%rdx,%rbx,1), %r10
        cmovl   %rbp, %rdx
        /* chain 3 */
        lea     (%rsi,%rbx,1), %rbp
        cmpq    -8(%rsi,%rbx,1), %r11
        cmovl   %rbp, %rsi

        jmp     .Llv

        /* final step: out = (base-sorted)/8 + (sorted[base] < key) */
.Lfin:
        cmpq    (%rax), %r8
        setl    %bpl
        movzbl  %bpl, %ebp
        sub     %r15, %rax
        sar     $3, %rax
        add     %rbp, %rax
        mov     %rax, 0(%r13)

        cmpq    (%rcx), %r9
        setl    %bpl
        movzbl  %bpl, %ebp
        sub     %r15, %rcx
        sar     $3, %rcx
        add     %rbp, %rcx
        mov     %rcx, 8(%r13)

        cmpq    (%rdx), %r10
        setl    %bpl
        movzbl  %bpl, %ebp
        sub     %r15, %rdx
        sar     $3, %rdx
        add     %rbp, %rdx
        mov     %rdx, 16(%r13)

        cmpq    (%rsi), %r11
        setl    %bpl
        movzbl  %bpl, %ebp
        sub     %r15, %rsi
        sar     $3, %rsi
        add     %rbp, %rsi
        mov     %rsi, 24(%r13)

        add     $32, %r14
        add     $32, %r13
        sub     $4, %r12
        jmp     .Lblock

        /* ---- tail: at most 3 left over ---------------------------------- */
.Ltail:
        test    %r12, %r12
        jle     .Lret

        mov     (%r14), %r8
        mov     %r15,   %rax
        mov     (%rsp), %rdi

.Ltl:
        cmp     $8, %rdi
        jbe     .Ltf
        mov     %rbx, %rdi
        shr     %rbx
        and     $-8, %rbx
        sub     %rbx, %rdi
        lea     (%rax,%rbx,1), %rbp
        cmpq    -8(%rax,%rbx,1), %r8
        cmovl   %rbp, %rax
        jmp     .Ltl

.Ltf:
        cmpq    (%rax), %r8
        setl    %bpl
        movzbl  %bpl, %ebp
        sub     %r15, %rax
        sar     $3, %rax
        add     %rbp, %rax
        mov     %rax, (%r13)

        add     $8, %r14
        add     $8, %r13
        dec     %r12
        jmp     .Ltail

.Lret:
        add     $8, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
