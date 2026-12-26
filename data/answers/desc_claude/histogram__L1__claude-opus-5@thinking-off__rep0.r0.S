    .text
    .globl histogram
    .type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist

histogram:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13

    mov     %rdi, %r8            # r8 = n
    mov     %rsi, %r9            # r9 = data
    mov     %rdx, %r10           # r10 = nbins
    mov     %rcx, %r11           # r11 = hist

    # ---- zero hist[0..nbins-1] ----
    xor     %rax, %rax
    mov     %r10, %rcx           # count
    test    %rcx, %rcx
    jle     .Lzero_done

    # vector zero fill with SSE2 (16 bytes = 2 longs)
    pxor    %xmm0, %xmm0
    mov     %rcx, %rdx
    and     $-8, %rdx            # multiple of 8 longs
    xor     %rbx, %rbx
    test    %rdx, %rdx
    je      .Lzero_tail
.Lzero_loop:
    movups  %xmm0, (%r11,%rbx,8)
    movups  %xmm0, 16(%r11,%rbx,8)
    movups  %xmm0, 32(%r11,%rbx,8)
    movups  %xmm0, 48(%r11,%rbx,8)
    add     $8, %rbx
    cmp     %rdx, %rbx
    jb      .Lzero_loop
.Lzero_tail:
    cmp     %rcx, %rbx
    jae     .Lzero_done
.Lzero_tail_loop:
    movq    $0, (%r11,%rbx,8)
    inc     %rbx
    cmp     %rcx, %rbx
    jb      .Lzero_tail_loop
.Lzero_done:

    # ---- accumulate ----
    test    %r8, %r8
    jle     .Ldone

    # Main loop: process 4 elements per iteration, unrolled.
    # Serial dependency on hist updates is unavoidable in general
    # (indices may repeat), but independent loads/addresses help.
    mov     %r8, %rdx
    and     $-4, %rdx            # number of elements in unrolled part
    xor     %rbx, %rbx           # i = 0
    test    %rdx, %rdx
    je      .Ltail

.Lmain_loop:
    mov     (%r9,%rbx,8), %rax
    mov     8(%r9,%rbx,8), %rbp
    mov     16(%r9,%rbx,8), %r12
    mov     24(%r9,%rbx,8), %r13

    incq    (%r11,%rax,8)
    incq    (%r11,%rbp,8)
    incq    (%r11,%r12,8)
    incq    (%r11,%r13,8)

    add     $4, %rbx
    cmp     %rdx, %rbx
    jb      .Lmain_loop

.Ltail:
    cmp     %r8, %rbx
    jae     .Ldone
.Ltail_loop:
    mov     (%r9,%rbx,8), %rax
    incq    (%r11,%rax,8)
    inc     %rbx
    cmp     %r8, %rbx
    jb      .Ltail_loop

.Ldone:
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
