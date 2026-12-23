        .text
        .p2align 4,,15
        .globl  lower_bound
        .type   lower_bound, @function

lower_bound:
        testq   %rdx, %rdx
        je      .Ldone

.Louter:
        movq    (%rcx), %r11          /* key = keys[t] */
        xorl    %eax, %eax            /* lo = 0 */
        movq    %rdi, %r9             /* hi = n */

.Linner:
        cmpq    %r9, %rax
        jge     .Lfound               /* finished when lo >= hi */

        movq    %r9, %r10
        subq    %rax, %r10            /* hi - lo */
        shrq    $1, %r10              /* (hi - lo) / 2 */
        addq    %rax, %r10            /* mid = lo + (hi - lo) / 2 */

        cmpq    %r11, (%rsi,%r10,8)
        jl      .L.less               /* sorted[mid] < key */

        movq    %r10, %r9             /* hi = mid */
        jmp     .Linner

.L.less:
        leaq    1(%r10), %rax         /* lo = mid + 1 */
        jmp     .Linner

.L.found equ .Lfound
.Lfound:
        movq    %rax, (%r8)           /* idx[t] = lo */
        addq    $8, %rcx
        addq    $8, %r8
        decq    %rdx
        jne     .Louter

.Ldone:
        ret

        .size   lower_bound, .-lower_bound
        .section .note.GNU-stack,"",@progbits
