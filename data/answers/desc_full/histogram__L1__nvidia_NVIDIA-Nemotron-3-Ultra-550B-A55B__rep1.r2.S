.globl histogram
.type histogram, @function
.align 16
histogram:
    # rdi = n, rsi = data, rdx = nbins, rcx = hist
    # Save arguments in caller-saved registers
    mov     %rdi, %r8           # r8 = n
    mov     %rsi, %r9           # r9 = data
    mov     %rdx, %r10          # r10 = nbins
    mov     %rcx, %r11          # r11 = hist

    # Zero hist array using AVX2 (32-byte stores)
    vxorps  %ymm0, %ymm0, %ymm0
    mov     %r11, %rdi          # rdi = hist pointer for zeroing
    mov     %r10, %rcx          # rcx = nbins
    mov     %rcx, %rax
    shr     $2, %rax            # rax = nbins / 4 (number of ymm stores)
    test    %rax, %rax
    jz      .Lz_rem
.Lz_vec:
    vmovdqu %ymm0, (%rdi)
    add     $32, %rdi
    dec     %rax
    jnz     .Lz_vec
.Lz_rem:
    and     $3, %rcx            # rcx = nbins % 4
    test    %rcx, %rcx
    jz      .Lz_done
    xor     %rax, %rax
.Lz_scalar:
    mov     %rax, (%rdi)
    add     $8, %rdi
    dec     %rcx
    jnz     .Lz_scalar
.Lz_done:

    # Histogram computation with 8x unrolling (no division needed)
    mov     %r8, %rcx           # rcx = n
    mov     %rcx, %rax
    shr     $3, %rax            # rax = n / 8 (loop counter)
    and     $7, %rcx            # rcx = n % 8 (remainder)
    # r9 = data pointer, r11 = hist base
    test    %rax, %rax
    jz      .Lh_rem

    .p2align 5
.Lh_loop8:
    mov     (%r9), %rdx
    addq    $1, (%r11,%rdx,8)
    mov     8(%r9), %rdx
    addq    $1, (%r11,%rdx,8)
    mov     16(%r9), %rdx
    addq    $1, (%r11,%rdx,8)
    mov     24(%r9), %rdx
    addq    $1, (%r11,%rdx,8)
    mov     32(%r9), %rdx
    addq    $1, (%r11,%rdx,8)
    mov     40(%r9), %rdx
    addq    $1, (%r11,%rdx,8)
    mov     48(%r9), %rdx
    addq    $1, (%r11,%rdx,8)
    mov     56(%r9), %rdx
    addq    $1, (%r11,%rdx,8)
    add     $64, %r9
    dec     %rax
    jnz     .Lh_loop8

.Lh_rem:
    test    %rcx, %rcx
    jz      .Lh_done
.Lh_rem_loop:
    mov     (%r9), %rdx
    addq    $1, (%r11,%rdx,8)
    add     $8, %r9
    dec     %rcx
    jnz     .Lh_rem_loop

.Lh_done:
    vzeroupper
    ret
.size histogram, .-histogram
