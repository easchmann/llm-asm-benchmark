# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

.globl histogram
.type histogram,@function

histogram:
    # Zero hist array: nbins elements, 8 bytes each
    xor     %rax, %rax
    mov     %rdx, %r8          # r8 = nbins (counter for zeroing)
    mov     %rcx, %r9          # r9 = hist pointer (for zeroing loop)

    cmp     $4, %r8
    jl      .zero_tail

    vpxor   %ymm0, %ymm0, %ymm0
    mov     %r8, %r10
    shr     $2, %r10           # r10 = nbins / 4
.zero_vec_loop:
    vmovdqu %ymm0, (%r9)
    add     $32, %r9
    dec     %r10
    jnz     .zero_vec_loop

    mov     %r8, %r10
    and     $3, %r10           # remaining elements
    jmp     .zero_tail_loop

.zero_tail:
    mov     %r8, %r10

.zero_tail_loop:
    test    %r10, %r10
    jz      .zero_done
    movq    $0, (%r9)
    add     $8, %r9
    dec     %r10
    jmp     .zero_tail_loop

.zero_done:
    # Now accumulate: for i in 0..n-1: hist[data[i]]++
    # rdi = n, rsi = data, rcx = hist
    test    %rdi, %rdi
    jz      .done

    xor     %r11, %r11          # r11 = i = 0
.loop:
    mov     (%rsi,%r11,8), %rax # rax = data[i]
    incq    (%rcx,%rax,8)       # hist[data[i]]++
    inc     %r11
    cmp     %rdi, %r11
    jl      .loop

.done:
    vzeroupper
    ret

.size histogram, .-histogram
