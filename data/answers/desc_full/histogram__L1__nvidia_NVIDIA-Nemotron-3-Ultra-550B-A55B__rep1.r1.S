.globl histogram
.type histogram, @function
.align 16
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    # Save arguments in caller-saved registers
    mov     %rdi, %r8           # r8 = n
    mov     %rcx, %r9           # r9 = hist base
    mov     %rsi, %r10          # r10 = data pointer

    # Zero hist array using AVX2 (32-byte stores)
    vxorps  %ymm0, %ymm0, %ymm0
    mov     %r9, %rdi           # rdi = hist pointer for zeroing
    mov     %rdx, %rcx          # rcx = nbins
    mov     %rcx, %rax
    shr     $2, %rax            # rax = nbins / 4 (number of ymm stores)
    test    %rax, %rax
    jz      .Lzero_remainder
.Lzero_loop:
    vmovdqu %ymm0, (%rdi)
    add     $32, %rdi
    dec     %rax
    jnz     .Lzero_loop
.Lzero_remainder:
    and     $3, %rcx            # rcx = nbins % 4
    test    %rcx, %rcx
    jz      .Lzero_done
    xor     %rax, %rax
.Lzero_scalar:
    mov     %rax, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jnz     .Lzero_scalar
.Lzero_done:

    # Histogram computation
    # Compute n/6 and n%6 for unrolled loop
    mov     %r8, %rax           # rax = n
    xor     %rdx, %rdx
    mov     $6, %rcx
    div     %rcx                # rax = quotient, rdx = remainder
    mov     %rax, %r11          # r11 = loop counter (number of 6-element chunks)
    test    %r11, %r11
    jz      .Lremainder

    .p2align 5
.Lhist_loop:
    mov     (%r10), %rax
    addq    $1, (%r9,%rax,8)
    mov     8(%r10), %rcx
    addq    $1, (%r9,%rcx,8)
    mov     16(%r10), %rdx
    addq    $1, (%r9,%rdx,8)
    mov     24(%r10), %rsi
    addq    $1, (%r9,%rsi,8)
    mov     32(%r10), %rdi
    addq    $1, (%r9,%rdi,8)
    mov     40(%r10), %r8
    addq    $1, (%r9,%r8,8)
    add     $48, %r10
    dec     %r11
    jnz     .Lhist_loop

.Lremainder:
    mov     %rdx, %rcx          # rcx = remainder (0-5)
    test    %rcx, %rcx
    jz      .Ldone
.Lrem_loop:
    mov     (%r10), %rax
    addq    $1, (%r9,%rax,8)
    add     $8, %r10
    dec     %rcx
    jnz     .Lrem_loop

.Ldone:
    vzeroupper
    ret
.size histogram, .-histogram
