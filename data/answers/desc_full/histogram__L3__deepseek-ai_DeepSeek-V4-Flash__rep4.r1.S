/* histogram.S - AVX2 implementation */
    .text
    .globl histogram
    .type histogram, @function

histogram:
    /* System V: rdi=n, rsi=data, rdx=nbins, rcx=hist */
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    /* Zero out histogram */
    mov     %rdx, %r8           /* r8 = nbins */
    xor     %eax, %eax
    mov     %rcx, %r9           /* r9 = hist pointer */
    mov     %rdx, %rcx          /* rcx = nbins for rep stos */
    rep stosq                   /* stosq uses rdi and rax */

    /* Check if n > 0 */
    test    %rdi, %rdi
    jz      .Ldone

    mov     %rdi, %r10          /* r10 = n */
    mov     %rsi, %r11          /* r11 = data pointer */
    mov     %r8, %r12           /* r12 = nbins */
    mov     %r9, %r13           /* r13 = hist pointer */

    /* Process in chunks of 8 using AVX2 */
    xor     %r14, %r14          /* r14 = index for data */

    /* Main loop - process 8 elements at a time */
    mov     %r10, %rax
    shr     $3, %rax            /* number of 8-element chunks */
    test    %rax, %rax
    jz      .Lremainder

    .align 16
.Lchunk_loop:
    vmovdqu (%r11,%r14,8), %ymm0
    /* Extract and increment each of the 8 lanes */
    vpextrq $0, %xmm0, %rbx
    incq    (%r13,%rbx,8)
    vpextrq $1, %xmm0, %rbx
    incq    (%r13,%rbx,8)
    vpextrq $2, %xmm0, %rbx
    incq    (%r13,%rbx,8)
    vpextrq $3, %xmm0, %rbx
    incq    (%r13,%rbx,8)
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $0, %xmm1, %rbx
    incq    (%r13,%rbx,8)
    vpextrq $1, %xmm1, %rbx
    incq    (%r13,%rbx,8)
    vpextrq $2, %xmm1, %rbx
    incq    (%r13,%rbx,8)
    vpextrq $3, %xmm1, %rbx
    incq    (%r13,%rbx,8)

    add     $8, %r14
    dec     %rax
    jnz     .Lchunk_loop

.Lremainder:
    /* Handle remaining elements (0-7) */
    mov     %r10, %rax
    and     $7, %rax
    test    %rax, %rax
    jz      .Ldone

    .align 16
.Lrem_loop:
    mov     (%r11,%r14,8), %rbx
    incq    (%r13,%rbx,8)
    inc     %r14
    dec     %rax
    jnz     .Lrem_loop

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
