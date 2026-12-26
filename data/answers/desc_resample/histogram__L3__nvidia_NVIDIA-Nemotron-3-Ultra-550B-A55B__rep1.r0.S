.section .text
.global histogram
.type histogram, @function
histogram:
    # Arguments per System V AMD64 ABI:
    #   rdi = n (long)
    #   rsi = data (const long*)
    #   rdx = nbins (long)
    #   rcx = hist (long*)

    # Copy arguments to caller-saved registers for convenience
    mov     %rdi, %r8          # r8  = n
    mov     %rsi, %r9          # r9  = data
    mov     %rdx, %r10         # r10 = nbins
    mov     %rcx, %r11         # r11 = hist

    # ------------------------------------------------------------------
    # Zero the histogram array (hist[0..nbins-1] = 0)
    # ------------------------------------------------------------------
    vxorps  %ymm0, %ymm0, %ymm0     # ymm0 = 0 (32 bytes)
    xor     %rax, %rax              # rax = index (in units of long)

    test    %r10, %r10
    jz      .Lzero_done             # nbins >= 1 by contract, but be safe

.Lzero_loop:
    cmp     $4, %r10
    jl      .Lzero_rem
    vmovdqu %ymm0, (%r11,%rax,8)    # store 4 zeros (32 bytes)
    add     $4, %rax
    sub     $4, %r10
    jmp     .Lzero_loop

.Lzero_rem:
    test    %r10, %r10
    jz      .Lzero_done
    movq    $0, (%r11,%rax,8)       # store single zero
    add     $1, %rax
    dec     %r10
    jmp     .Lzero_rem

.Lzero_done:

    # ------------------------------------------------------------------
    # Count occurrences: for each value v in data, do hist[v]++
    # ------------------------------------------------------------------
    test    %r8, %r8
    jz      .Lcount_done

.Lcount_loop:
    cmp     $4, %r8
    jl      .Lcount_rem

    # Load four values from data (each 8 bytes)
    mov     (%r9), %rax
    mov     8(%r9), %rcx
    mov     16(%r9), %rdx
    mov     24(%r9), %r10

    # Increment corresponding histogram bins
    incq    (%r11,%rax,8)
    incq    (%r11,%rcx,8)
    incq    (%r11,%rdx,8)
    incq    (%r11,%r10,8)

    add     $32, %r9                # advance data pointer by 4 elements
    sub     $4, %r8                 # decrease remaining count
    jmp     .Lcount_loop

.Lcount_rem:
    test    %r8, %r8
    jz      .Lcount_done
    mov     (%r9), %rax
    incq    (%r11,%rax,8)
    add     $8, %r9
    dec     %r8
    jmp     .Lcount_rem

.Lcount_done:
    ret

.size histogram, .-histogram
