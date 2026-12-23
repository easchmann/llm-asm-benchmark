# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

.globl histogram
.type histogram,@function

histogram:
    # zero hist[0..nbins-1]
    xor     %eax, %eax
    mov     %rdx, %r8          # r8 = nbins (counter for zeroing)
    mov     %rcx, %r9          # r9 = hist pointer for zeroing loop
    test    %r8, %r8
    jz      .Ldone_zero
.Lzero_loop:
    movq    $0, (%r9)
    add     $8, %r9
    dec     %r8
    jnz     .Lzero_loop
.Ldone_zero:

    # main counting loop
    # rdi = n, rsi = data, rcx = hist
    test    %rdi, %rdi
    jz      .Lret

    xor     %r8, %r8           # r8 = index i
.Lloop:
    mov     (%rsi,%r8,8), %rax # data[i]
    inc     %rax
    imul    $8, %rax, %rdx
    add     %rcx, %rdx         # &hist[data[i]] (via hist + (data[i]+1)*8 - 8)
    # actually compute properly below
    jmp .Lfix
.Lfix:
    mov     (%rsi,%r8,8), %rax # reload data[i]
    lea     (%rcx,%rax,8), %rdx
    incq    (%rdx)
    inc     %r8
    cmp     %rdi, %r8
    jl      .Lloop

.Lret:
    ret
