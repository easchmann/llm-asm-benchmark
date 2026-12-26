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

    # ---- zero hist[0..nbins-1] ----
    xor     %rax, %rax              # index
    mov     %rdx, %r8               # nbins
    pxor    %xmm0, %xmm0

    mov     %r8, %r9
    and     $-4, %r9                # nbins rounded down to multiple of 4
    je      .Lzero_tail

.Lzero_loop:
    movups  %xmm0, (%rcx,%rax,8)
    movups  %xmm0, 16(%rcx,%rax,8)
    add     $4, %rax
    cmp     %r9, %rax
    jb      .Lzero_loop

.Lzero_tail:
    cmp     %r8, %rax
    jae     .Lzero_done
.Lzero_tail_loop:
    movq    $0, (%rcx,%rax,8)
    inc     %rax
    cmp     %r8, %rax
    jb      .Lzero_tail_loop
.Lzero_done:

    # ---- main accumulation ----
    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdi, %r9               # n
    mov     %r9, %r10
    and     $-4, %r10               # n rounded down to multiple of 4
    xor     %rax, %rax              # i
    je      .Lmain_tail

.Lmain_loop:
    # load 4 indices
    mov     (%rsi,%rax,8), %r8
    mov     8(%rsi,%rax,8), %r11
    mov     16(%rsi,%rax,8), %rbx
    mov     24(%rsi,%rax,8), %rbp

    # increment with store-forwarding-friendly ordering:
    # read all four counters first, then add/store, handling collisions.
    mov     (%rcx,%r8,8), %r12
    add     $1, %r12
    mov     %r12, (%rcx,%r8,8)

    mov     (%rcx,%r11,8), %r13
    add     $1, %r13
    mov     %r13, (%rcx,%r11,8)

    mov     (%rcx,%rbx,8), %r12
    add     $1, %r12
    mov     %r12, (%rcx,%rbx,8)

    mov     (%rcx,%rbp,8), %r13
    add     $1, %r13
    mov     %r13, (%rcx,%rbp,8)

    add     $4, %rax
    cmp     %r10, %rax
    jb      .Lmain_loop

.Lmain_tail:
    cmp     %r9, %rax
    jae     .Ldone
.Lmain_tail_loop:
    mov     (%rsi,%rax,8), %r8
    addq    $1, (%rcx,%r8,8)
    inc     %rax
    cmp     %r9, %rax
    jb      .Lmain_tail_loop

.Ldone:
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
