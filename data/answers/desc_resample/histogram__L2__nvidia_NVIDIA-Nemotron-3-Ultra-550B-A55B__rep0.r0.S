.text
.globl histogram
.type histogram, @function
histogram:
    # System V AMD64 calling convention:
    # RDI = n (number of elements)
    # RSI = data (const long *)
    # RDX = nbins (number of bins)
    # RCX = hist (long *)

    # Save callee-saved registers we might use (none used here, but good practice if we used RBX, RBP, R12-R15)
    # We use only caller-saved registers: R8-R11, RAX, R10, R11.

    # Step 1: Zero-initialize hist array of size nbins.
    mov     %rcx, %r8            # r8 = hist pointer
    mov     %rdx, %r9            # r9 = nbins
    xor     %rax, %rax           # rax = element index = 0
    vxorpd  %ymm0, %ymm0, %ymm0  # ymm0 = 0 (256-bit zero)

    cmp     $4, %r9
    jl      .L_zero_scalar_start

.L_zero_vector:
    vmovdqu %ymm0, (%r8,%rax,8)  # store 4 zeros (32 bytes)
    add     $4, %rax
    cmp     %rax, %r9
    jg      .L_zero_vector

.L_zero_scalar_start:
    cmp     %rax, %r9
    jle     .L_zero_done
.L_zero_scalar_loop:
    movq    $0, (%r8,%rax,8)
    inc     %rax
    cmp     %rax, %r9
    jl      .L_zero_scalar_loop

.L_zero_done:
    # Step 2: Build histogram
    mov     %rdi, %r10           # r10 = n
    mov     %rsi, %r9            # r9 = data pointer
    xor     %rax, %rax           # rax = i = 0

    test    %r10, %r10
    jz      .L_hist_done

    # Unroll by 4 for better ILP
    sub     $3, %r10
    jle     .L_hist_tail

.L_hist_loop4:
    # Load 4 data elements and increment corresponding hist bins
    mov     (%r9,%rax,8), %r11
    incq    (%r8,%r11,8)

    mov     8(%r9,%rax,8), %r11
    incq    (%r8,%r11,8)

    mov     16(%r9,%rax,8), %r11
    incq    (%r8,%r11,8)

    mov     24(%r9,%rax,8), %r11
    incq    (%r8,%r11,8)

    add     $4, %rax
    cmp     %rax, %r10
    jge     .L_hist_loop4

.L_hist_tail:
    add     $3, %r10             # restore n
    cmp     %rax, %r10
    jle     .L_hist_done

.L_hist_tail_loop:
    mov     (%r9,%rax,8), %r11
    incq    (%r8,%r11,8)
    inc     %rax
    cmp     %rax, %r10
    jl      .L_hist_tail_loop

.L_hist_done:
    vzeroupper                   # clean up YMM state
    ret

.size histogram, .-histogram
