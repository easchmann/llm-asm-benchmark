.text
.global histogram
.type histogram, @function

histogram:
    .cfi_startproc
    # System V AMD64 ABI:
    # RDI = n          (number of data elements)
    # RSI = data       (pointer to input array of long)
    # RDX = nbins      (number of bins)
    # RCX = hist       (pointer to output histogram array of long)

    # Save callee-saved registers used for persistent values
    push    %rbx
    .cfi_def_cfa_offset 16
    .cfi_offset %rbx, -16
    push    %rbp
    .cfi_def_cfa_offset 24
    .cfi_offset %rbp, -24
    push    %r12
    .cfi_def_cfa_offset 32
    .cfi_offset %r12, -32

    # Preserve hist base pointer in callee-saved register
    mov     %rcx, %r12        # r12 = hist base

    # ---------------------------------------------------------
    # Initialize histogram array to zero (vectorized 4x64-bit)
    # ---------------------------------------------------------
    mov     %r12, %r8         # r8 = hist cursor
    xor     %eax, %eax        # rax = 0 (scalar zero)
    vpxor   %ymm0, %ymm0, %ymm0   # ymm0 = 4x64-bit zeros
    mov     %rdx, %rcx        # rcx = nbins
    test    %rcx, %rcx
    jz      .L_init_done

    mov     %rcx, %r9
    shr     $2, %r9           # r9 = nbins / 4
    test    %r9, %r9
    jz      .L_init_remainder

.L_init_loop4:
    vmovdqu %ymm0, (%r8)
    add     $32, %r8
    dec     %r9
    jnz     .L_init_loop4

.L_init_remainder:
    mov     %rcx, %r9
    and     $3, %r9           # r9 = nbins % 4
    test    %r9, %r9
    jz      .L_init_done

.L_init_loop1:
    mov     %rax, (%r8)
    add     $8, %r8
    dec     %r9
    jnz     .L_init_loop1

.L_init_done:

    # ---------------------------------------------------------
    # Main counting loop: process data elements
    # Vectorized loads (4 elements/iter), scalar increments via stack spill
    # ---------------------------------------------------------
    mov     %rsi, %r8         # r8 = data cursor
    mov     %rdi, %r9         # r9 = n
    shr     $2, %r9           # r9 = n / 4
    test    %r9, %r9
    jz      .L_count_remainder

    sub     $32, %rsp         # 32-byte spill slot (16-byte aligned)
    .cfi_def_cfa_offset 64

.L_count_loop4:
    vmovdqu (%r8), %ymm1      # load 4 indices (256-bit)
    add     $32, %r8
    vmovdqu %ymm1, (%rsp)     # spill to stack for scalar extraction

    mov     (%rsp), %rax      # index 0
    incq    (%r12,%rax,8)     # hist[index0]++
    mov     8(%rsp), %rax     # index 1
    incq    (%r12,%rax,8)     # hist[index1]++
    mov     16(%rsp), %rax    # index 2
    incq    (%r12,%rax,8)     # hist[index2]++
    mov     24(%rsp), %rax    # index 3
    incq    (%r12,%rax,8)     # hist[index3]++

    dec     %r9
    jnz     .L_count_loop4

    add     $32, %rsp         # restore stack
    .cfi_def_cfa_offset 32

.L_count_remainder:
    mov     %rdi, %r9
    and     $3, %r9           # r9 = n % 4
    test    %r9, %r9
    jz      .L_count_done

.L_count_loop1:
    mov     (%r8), %rax       # load single index
    add     $8, %r8
    incq    (%r12,%rax,8)     # hist[index]++
    dec     %r9
    jnz     .L_count_loop1

.L_count_done:
    # Epilogue
    vzeroupper                # clean AVX->SSE transition
    pop     %r12
    .cfi_def_cfa_offset 24
    pop     %rbp
    .cfi_def_cfa_offset 16
    pop     %rbx
    .cfi_def_cfa_offset 8
    ret
    .cfi_endproc

.size histogram, .-histogram
