    .text
    .globl histogram
    .type histogram, @function

histogram:
    # Arguments:
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist

    push   %rbp
    mov    %rsp, %rbp

    # Zero out hist
    test   %rdx, %rdx
    jle    .Lzero_done
    xor    %eax, %eax
    cmp    $32, %rdx
    jl     .Lzero_small

    # Vectorized zero using 32-byte stores (AVX2)
    vpxor  %ymm0, %ymm0, %ymm0
    mov    %rdx, %r8
    shr    $2, %r8            # number of 4-element groups (each 32 bytes)
    lea    (%rcx), %r9
.Lzero_loop:
    vmovdqu %ymm0, (%r9)
    add    $32, %r9
    dec    %r8
    jnz    .Lzero_loop

    # Handle remainder (less than 4 longs)
    mov    %rdx, %r8
    and    $3, %r8
    jz     .Lzero_done
    mov    %r8, %r10
    shl    $3, %r10
    lea    (%rcx,%rdx,8), %r9   # end of hist
    sub    %r10, %r9
.Lzero_rem:
    movq   $0, (%r9)
    add    $8, %r9
    dec    %r8
    jnz    .Lzero_rem
    jmp    .Lzero_done

.Lzero_small:
    # Small count fallback: scalar loop
    xor    %eax, %eax
.Lzero_small_loop:
    movq   $0, (%rcx,%rax,8)
    inc    %rax
    cmp    %rdx, %rax
    jl     .Lzero_small_loop

.Lzero_done:

    # Now accumulate histogram
    test   %rdi, %rdi
    jle    .Ldone

    xor    %eax, %eax          # i = 0
.Ldata_loop:
    mov    (%rsi,%rax,8), %r8  # val = data[i]
    incq   (%rcx,%r8,8)        # hist[val]++
    inc    %rax
    cmp    %rdi, %rax
    jl     .Ldata_loop

.Ldone:
    pop    %rbp
    ret
    .size histogram, .-histogram
