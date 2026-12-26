.section .text
.global histogram
.type histogram, @function

histogram:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $32, %rsp          # 32-byte temporary buffer for vector load

    # Save arguments to caller-saved registers for convenience
    movq    %rcx, %r8          # hist
    movq    %rsi, %r9          # data
    movq    %rdi, %r10         # n
    movq    %rdx, %r11         # nbins

    # ---------- Zero hist ----------
    vxorpd  %ymm0, %ymm0, %ymm0

    movq    %r11, %rax
    shrq    $2, %rax           # nbins / 4
    testq   %rax, %rax
    jz      .Lzero_rem
    movq    %r8, %rdi          # hist pointer
.Lzero_loop:
    vmovdqu %ymm0, (%rdi)
    addq    $32, %rdi
    decq    %rax
    jnz     .Lzero_loop

.Lzero_rem:
    movq    %r11, %rax
    andq    $3, %rax           # nbins % 4
    testq   %rax, %rax
    jz      .Lzero_done
    movq    %rax, %rcx
    movq    %r11, %rax
    andq    $-4, %rax          # round down to multiple of 4
    leaq    (%r8,%rax,8), %rdi # hist + (nbins & ~3)
    xorq    %rax, %rax
.Lzero_rem_loop:
    movq    %rax, (%rdi)
    addq    $8, %rdi
    decq    %rcx
    jnz     .Lzero_rem_loop

.Lzero_done:

    # ---------- Process data ----------
    movq    %r10, %rax
    shrq    $2, %rax           # n / 4
    testq   %rax, %rax
    jz      .Ldata_rem
    movq    %rax, %rcx         # loop counter
    movq    %r9, %rsi          # data pointer
.Ldata_loop:
    vmovdqu (%rsi), %ymm1      # load 4 longs
    vmovdqu %ymm1, (%rsp)      # store to temporary buffer

    movq    (%rsp), %rax
    incq    (%r8,%rax,8)       # hist[data[i]]++
    movq    8(%rsp), %rax
    incq    (%r8,%rax,8)
    movq    16(%rsp), %rax
    incq    (%r8,%rax,8)
    movq    24(%rsp), %rax
    incq    (%r8,%rax,8)

    addq    $32, %rsi
    decq    %rcx
    jnz     .Ldata_loop

.Ldata_rem:
    movq    %r10, %rax
    andq    $-4, %rax          # round down to multiple of 4
    leaq    (%r9,%rax,8), %rsi # data + (n & ~3)
    movq    %r10, %rcx
    andq    $3, %rcx           # n % 4
    testq   %rcx, %rcx
    jz      .Ldone
.Ldata_rem_loop:
    movq    (%rsi), %rax
    incq    (%r8,%rax,8)
    addq    $8, %rsi
    decq    %rcx
    jnz     .Ldata_rem_loop

.Ldone:
    vzeroupper
    leave
    ret

.size histogram, .-histogram
