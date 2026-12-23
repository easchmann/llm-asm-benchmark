/* histogram.s */
.globl histogram

.text

histogram:
    /* Clear histogram */
    xor    %rax, %rax          /* b = 0 */
clear_loop:
    cmp    %rdx, %rax          /* b < nbins? */
    jge    count_start
    movq   $0, (%rcx, %rax, 8) /* hist[b] = 0 */
    inc    %rax
    jmp    clear_loop

count_start:
    xor    %rax, %rax          /* i = 0 */
count_loop:
    cmp    %rdi, %rax          /* i < n? */
    jge    done
    mov    (%rsi, %rax, 8), %r8 /* r8 = data[i] */
    incq   (%rcx, %r8, 8)      /* hist[data[i]]++ */
    inc    %rax
    jmp    count_loop

done:
    ret
