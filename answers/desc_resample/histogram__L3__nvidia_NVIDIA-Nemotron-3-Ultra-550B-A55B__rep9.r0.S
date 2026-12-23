.section .text
.globl histogram
.type histogram, @function
.p2align 4
histogram:
.cfi_startproc
    # Arguments: %rdi = n, %rsi = data, %rdx = nbins, %rcx = hist
    movq    %rdi, %r8          # n
    movq    %rsi, %r9          # data
    movq    %rdx, %r10         # nbins
    # %rcx = hist (preserved)

    # Zero hist array
    movq    %rcx, %r11         # %r11 = hist pointer for zeroing
    vxorps  %ymm0, %ymm0, %ymm0
    movq    %r10, %rax
    shrq    $2, %rax           # %rax = nbins / 4
    testq   %rax, %rax
    jz      .Lzero_rem
.Lzero_loop4:
    vmovdqu %ymm0, (%r11)
    addq    $32, %r11
    decq    %rax
    jnz     .Lzero_loop4
.Lzero_rem:
    andq    $3, %r10           # %r10 = nbins % 4
    testq   %r10, %r10
    jz      .Lzero_done
.Lzero_loop1:
    movq    $0, (%r11)
    addq    $8, %r11
    decq    %r10
    jnz     .Lzero_loop1
.Lzero_done:

    # Main loop: process data in chunks of 4
.Lmain_loop4:
    cmpq    $4, %r8
    jl      .Lmain_loop1
    vmovdqu (%r9), %ymm0
    # Process first element (low 64 bits of %xmm0)
    vmovq   %xmm0, %rax
    addq    $1, (%rcx, %rax, 8)
    # Second element
    vpsrldq $8, %xmm0, %xmm0
    vmovq   %xmm0, %rax
    addq    $1, (%rcx, %rax, 8)
    # Third element (high 128 bits of %ymm0)
    vextracti128 $1, %ymm0, %xmm0
    vmovq   %xmm0, %rax
    addq    $1, (%rcx, %rax, 8)
    # Fourth element
    vpsrldq $8, %xmm0, %xmm0
    vmovq   %xmm0, %rax
    addq    $1, (%rcx, %rax, 8)
    # Advance pointers
    addq    $32, %r9
    subq    $4, %r8
    jmp     .Lmain_loop4

.Lmain_loop1:
    testq   %r8, %r8
    jz      .Ldone
    movq    (%r9), %rax
    addq    $1, (%rcx, %rax, 8)
    addq    $8, %r9
    decq    %r8
    jmp     .Lmain_loop1

.Ldone:
    ret
.cfi_endproc
.size histogram, .-histogram
