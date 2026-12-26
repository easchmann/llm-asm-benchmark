.file "histogram.S"
.text
.globl histogram
.type histogram, @function
histogram:
    .cfi_startproc
    # Arguments:
    # rdi = n
    # rsi = data
    # rdx = nbins
    # rcx = hist

    # Zero histogram using AVX2 (256-bit stores, 4 longs per store)
    vxorps  %ymm0, %ymm0, %ymm0          # zero vector
    mov     %rcx, %rax                   # rax = hist pointer
    mov     %rdx, %r8                    # r8 = nbins counter

zero_loop:
    cmp     $4, %r8
    jl      zero_remainder
    vmovdqu %ymm0, (%rax)                # store 4 zeros
    add     $32, %rax                    # advance pointer by 4*8=32 bytes
    sub     $4, %r8
    jmp     zero_loop

zero_remainder:
    test    %r8, %r8
    jz      zero_done
    movq    $0, (%rax)                   # scalar store for remainder
    add     $8, %rax
    dec     %r8
    jmp     zero_remainder

zero_done:
    # Histogram computation
    # rdi = n, rsi = data, rcx = hist (base)
    mov     %rdi, %r8                    # r8 = n
    test    %r8, %r8
    jz      done

    # Process 4 elements per iteration
    mov     %r8, %r9
    shr     $2, %r9                      # r9 = n/4
    jz      histogram_remainder

histogram_loop4:
    # Load 4 data elements
    mov     (%rsi), %rax
    incq    (%rcx,%rax,8)
    mov     8(%rsi), %rax
    incq    (%rcx,%rax,8)
    mov     16(%rsi), %rax
    incq    (%rcx,%rax,8)
    mov     24(%rsi), %rax
    incq    (%rcx,%rax,8)
    add     $32, %rsi                    # advance data pointer by 4*8=32 bytes
    dec     %r9
    jnz     histogram_loop4

histogram_remainder:
    and     $3, %r8                      # r8 = n % 4
    jz      done

histogram_loop1:
    mov     (%rsi), %rax
    incq    (%rcx,%rax,8)
    add     $8, %rsi
    dec     %r8
    jnz     histogram_loop1

done:
    vzeroupper                           # avoid AVX-SSE transition penalty
    ret
    .cfi_endproc
.size histogram, .-histogram
