/* histogram: Count occurrences of each value in data */
.globl histogram

/* 
   Arguments (System V):
   rdi = n
   rsi = data pointer
   rdx = nbins
   rcx = hist pointer
*/

histogram:
    push   %rbp
    mov    %rsp, %rbp

    /* Zero out hist array (nbins entries) */
    xor    %eax, %eax
    test   %rdx, %rdx
    jz     .Ldone
    mov    %rdx, %r8          /* use r8 as counter for nbins */
    mov    %rcx, %r9          /* hist pointer stored in r9 */

.Lzero_loop:
    movq   $0, (%r9)
    add    $8, %r9
    dec    %r8
    jnz    .Lzero_loop

    /* Count occurrences */
    xor    %r10d, %r10d       /* r10 = i = 0 */
.Lloop:
    cmp    %rdi, %r10
    jge    .Ldone

    mov    (%rsi, %r10, 8), %r11   /* r11 = data[i] */
    incq   (%rcx, %r11, 8)          /* hist[data[i]]++ */
    inc    %r10
    jmp    .Lloop

.Ldone:
    pop    %rbp
    ret
