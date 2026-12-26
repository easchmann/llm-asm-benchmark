/* popcount.S - computes bit counts for an array */
    .text
    .globl popcount
    .type popcount, @function

popcount:
    /* 
       Arguments:
         rdi = n
         rsi = a (pointer to unsigned long array)
         rdx = counts (pointer to long array)
    */

    xor    %eax, %eax              /* i = 0 */

.Lloop:
    cmp    %rdi, %rax              /* i < n ? */
    jge    .Ldone

    movq   (%rsi,%rax,8), %rcx     /* v = a[i] */

    /* popcount using bit trick (v & (v-1)) */
    xor    %r8d, %r8d              /* c = 0 */
.Linner:
    test   %rcx, %rcx
    jz     .Lstore
    lea    -1(%rcx), %r9
    and    %r9, %rcx
    inc    %r8d
    jmp    .Linner

.Lstore:
    movq   %r8, (%rdx,%rax,8)      /* counts[i] = c */
    inc    %rax
    jmp    .Lloop

.Ldone:
    ret
    .size popcount, .-popcount
