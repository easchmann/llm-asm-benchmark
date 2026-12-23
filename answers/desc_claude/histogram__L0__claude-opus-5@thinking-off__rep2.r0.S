    .text
    .globl histogram
    .type   histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    push    %rbx
    push    %rbp
    push    %r12

    # ---------------- zero hist[0..nbins-1] ----------------
    xor     %rax, %rax              # byte index into hist
    mov     %rdx, %r8
    shl     $3, %r8                 # total bytes = nbins*8

    # try AVX path if available? Use SSE2 unconditionally (always present on x86-64).
    pxor    %xmm0, %xmm0

    mov     %r8, %r9
    and     $-64, %r9               # bytes covered by 64-byte blocks
    test    %r9, %r9
    je      .Lzero_tail

.Lzero64:
    movups  %xmm0, (%rcx,%rax)
    movups  %xmm0, 16(%rcx,%rax)
    movups  %xmm0, 32(%rcx,%rax)
    movups  %xmm0, 48(%rcx,%rax)
    add     $64, %rax
    cmp     %r9, %rax
    jb      .Lzero64

.Lzero_tail:
    # remaining bytes: r8 - rax, a multiple of 8, < 64
    cmp     %r8, %rax
    jae     .Lzero_done
.Lzero8:
    movq    $0, (%rcx,%rax)
    add     $8, %rax
    cmp     %r8, %rax
    jb      .Lzero8

.Lzero_done:

    # ---------------- accumulate ----------------
    test    %rdi, %rdi
    jle     .Ldone

    xor     %rax, %rax              # i
    mov     %rdi, %r9
    and     $-4, %r9                # n rounded down to multiple of 4
    test    %r9, %r9
    je      .Lacc_tail

.Lacc4:
    mov     (%rsi,%rax,8), %r8
    mov     8(%rsi,%rax,8), %r10
    mov     16(%rsi,%rax,8), %r11
    mov     24(%rsi,%rax,8), %rbx

    lea     (%rcx,%r8,8), %r8
    lea     (%rcx,%r10,8), %r10
    lea     (%rcx,%r11,8), %r11
    lea     (%rcx,%rbx,8), %rbx

    # Sequential read-modify-write keeps correctness under aliasing.
    mov     (%r8), %rbp
    add     $1, %rbp
    mov     %rbp, (%r8)

    mov     (%r10), %r12
    add     $1, %r12
    mov     %r12, (%r10)

    mov     (%r11), %rbp
    add     $1, %rbp
    mov     %rbp, (%r11)

    mov     (%rbx), %r12
    add     $1, %r12
    mov     %r12, (%rbx)

    add     $4, %rax
    cmp     %r9, %rax
    jb      .Lacc4

.Lacc_tail:
    cmp     %rdi, %rax
    jae     .Ldone
.Lacc1:
    mov     (%rsi,%rax,8), %r8
    incq    (%rcx,%r8,8)
    add     $1, %rax
    cmp     %rdi, %rax
    jb      .Lacc1

.Ldone:
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   histogram, .-histogram
    .section .note.GNU-stack,"",@progbits
