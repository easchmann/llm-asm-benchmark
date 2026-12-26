.globl histogram
.type histogram, @function
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    mov     %rsi, %r8             # %r8 = data pointer
    mov     %rcx, %r9             # %r9 = hist pointer
    lea     (%rsi,%rdi,8), %r10   # %r10 = data + n (end pointer)
    lea     -32(%r10), %r11       # %r11 = end - 4 elements

    cmp     %r8, %r11
    ja      .Ltail                # fewer than 4 elements? jump to tail

.Lloop:
    mov     (%r8), %rax
    incq    (%r9,%rax,8)
    mov     8(%r8), %rax
    incq    (%r9,%rax,8)
    mov     16(%r8), %rax
    incq    (%r9,%rax,8)
    mov     24(%r8), %rax
    incq    (%r9,%rax,8)

    add     $32, %r8
    cmp     %r8, %r11
    jbe     .Lloop                # continue while %r8 <= end-32

.Ltail:
    cmp     %r8, %r10
    jae     .Lend                 # no remaining elements

    mov     (%r8), %rax
    incq    (%r9,%rax,8)
    add     $8, %r8
    cmp     %r8, %r10
    jae     .Lend

    mov     (%r8), %rax
    incq    (%r9,%rax,8)
    add     $8, %r8
    cmp     %r8, %r10
    jae     .Lend

    mov     (%r8), %rax
    incq    (%r9,%rax,8)

.Lend:
    ret
.size histogram, .-histogram
