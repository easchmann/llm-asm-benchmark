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
    push    %r14
    push    %r15

    # ---- zero hist[0..nbins-1] ----
    xor     %rax, %rax
    mov     %rdx, %r8            # r8 = nbins (counter)
    mov     %rcx, %r9            # r9 = cursor

    # vector zeroing with SSE2 (16 bytes = 2 longs at a time)
    pxor    %xmm0, %xmm0
    mov     %r8, %r10
    and     $-8, %r10            # r10 = nbins rounded down to multiple of 8
    je      .Lzero_tail_setup
    lea     (%r9,%r10,8), %r11   # end pointer for vector part
.Lzero_loop:
    movups  %xmm0, (%r9)
    movups  %xmm0, 16(%r9)
    movups  %xmm0, 32(%r9)
    movups  %xmm0, 48(%r9)
    add     $64, %r9
    cmp     %r11, %r9
    jb      .Lzero_loop

.Lzero_tail_setup:
    mov     %r8, %r11
    and     $7, %r11             # remaining elements
    je      .Lzero_done
.Lzero_tail:
    movq    $0, (%r9)
    add     $8, %r9
    dec     %r11
    jne     .Lzero_tail
.Lzero_done:

    # ---- accumulate ----
    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdi, %r8            # remaining count
    mov     %rsi, %r9            # data cursor

    # process 4 at a time, software-pipelined scalar increments.
    cmp     $4, %r8
    jb      .Lacc_tail

    mov     %r8, %r10
    and     $-4, %r10
    lea     (%r9,%r10,8), %r11   # end of 4-wide region

.Lacc_loop4:
    mov     0(%r9), %rax
    mov     8(%r9), %rbx
    mov     16(%r9), %rbp
    mov     24(%r9), %r12

    lea     (%rcx,%rax,8), %r13
    lea     (%rcx,%rbx,8), %r14
    lea     (%rcx,%rbp,8), %r15
    lea     (%rcx,%r12,8), %rdx

    # must be done in order because of possible aliasing of bins
    addq    $1, (%r13)
    addq    $1, (%r14)
    addq    $1, (%r15)
    addq    $1, (%rdx)

    add     $32, %r9
    cmp     %r11, %r9
    jb      .Lacc_loop4

    mov     %r8, %rax
    and     $3, %rax
    mov     %rax, %r8

.Lacc_tail:
    test    %r8, %r8
    je      .Ldone
.Lacc_tail_loop:
    mov     (%r9), %rax
    addq    $1, (%rcx,%rax,8)
    add     $8, %r9
    dec     %r8
    jne     .Lacc_tail_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
