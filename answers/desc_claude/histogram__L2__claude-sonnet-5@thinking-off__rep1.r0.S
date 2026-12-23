.globl histogram
.text
histogram:
    /* rdi = n, rsi = data, rdx = nbins, rcx = hist */

    /* zero the histogram array */
    xor     %eax, %eax
    mov     %rdx, %r8
    mov     %rcx, %r9
zero_loop:
    test    %r8, %r8
    jz      zero_done
    movq    $0, (%r9)
    add     $8, %r9
    dec     %r8
    jmp     zero_loop
zero_done:

    /* main counting loop */
    xor     %r10, %r10        /* index i = 0 */
count_loop:
    cmp     %r10, %rdi
    jle     count_done
    mov     (%rsi, %r10, 8), %rax   /* bin = data[i] */
    incq    (%rcx, %rax, 8)
    inc     %r10
    jmp     count_loop
count_done:
    ret
