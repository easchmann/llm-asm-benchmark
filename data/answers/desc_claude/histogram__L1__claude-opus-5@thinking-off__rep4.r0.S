    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist
histogram:
    push    %rbx
    push    %rbp
    push    %r12

    mov     %rcx, %r8              # r8 = hist
    mov     %rdx, %r9              # r9 = nbins

    # ---- zero hist[0..nbins-1] ----
    xor     %rax, %rax
    mov     %r9, %r10              # counter
    mov     %r8, %r11              # ptr

    cmp     $4, %r10
    jb      .Lzero_tail

    pxor    %xmm0, %xmm0
.Lzero_loop4:
    movdqu  %xmm0, (%r11)
    movdqu  %xmm0, 16(%r11)
    add     $32, %r11
    sub     $4, %r10
    cmp     $4, %r10
    jae     .Lzero_loop4

.Lzero_tail:
    test    %r10, %r10
    jz      .Lzero_done
.Lzero_tail_loop:
    movq    $0, (%r11)
    add     $8, %r11
    dec     %r10
    jnz     .Lzero_tail_loop
.Lzero_done:

    # ---- accumulate ----
    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdi, %r10             # remaining
    mov     %rsi, %r11             # data ptr

    cmp     $4, %r10
    jb      .Lacc_tail

.Lacc_loop4:
    mov     (%r11), %rax
    mov     8(%r11), %rbx
    mov     16(%r11), %rbp
    mov     24(%r11), %r12
    incq    (%r8,%rax,8)
    incq    (%r8,%rbx,8)
    incq    (%r8,%rbp,8)
    incq    (%r8,%r12,8)
    add     $32, %r11
    sub     $4, %r10
    cmp     $4, %r10
    jae     .Lacc_loop4

.Lacc_tail:
    test    %r10, %r10
    jz      .Ldone
.Lacc_tail_loop:
    mov     (%r11), %rax
    incq    (%r8,%rax,8)
    add     $8, %r11
    dec     %r10
    jnz     .Lacc_tail_loop

.Ldone:
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
