    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    .cfi_startproc
    /* System V args: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx.
       rdx  = remaining key count
       rcx  = keys pointer      r8 = idx pointer
       r10  = current key
       r11  = lo                rax = hi
       r9   = mid
       rdi/rsi stay unchanged.  Nothing to preserve, no calls made.        */

    test    %rdx, %rdx
    jle     .Ldone

    .p2align 4
.Lkey_loop:
    mov     (%rcx), %r10            /* r10 = keys[t]                     */
    xor     %r11, %r11              /* lo = 0                            */
    mov     %rdi, %rax              /* hi = n                            */

    .p2align 4
.Lbin:
    cmp     %rax, %r11              /* lo < hi ?                         */
    jge     .Lstore                 /* done: answer is lo = r11          */

    mov     %rax, %r9               /* r9 = hi                           */
    sub     %r11, %r9               /* r9 = hi - lo   (>= 0)             */
    shr     %r9                     /* r9 = (hi - lo) / 2                */
    lea     (%r11,%r9), %r9         /* mid = lo + (hi-lo)/2              */

    cmp     %r10, (%rsi,%r9,8)      /* flags: sorted[mid] - key          */
    jge     .Lsethi                 /* sorted[mid] >= key -> hi = mid    */
    lea     1(%r9), %r11            /* sorted[mid] < key  -> lo = mid+1  */
    jmp     .Lbin

.Lsethi:
    mov     %r9, %rax               /* hi = mid                          */
    jmp     .Lbin

.Lstore:
    mov     %r11, (%r8)             /* idx[t] = lo                       */
    add     $8, %rcx                /* next key                          */
    add     $8, %r8                 /* next output slot                  */
    dec     %rdx
    jnz     .Lkey_loop

.Ldone:
    ret
    .cfi_endproc
    .size lower_bound, .-lower_bound

    .section .note.GNU-stack,"",@progbits
