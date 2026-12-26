.section .text
.globl scal
.type scal, @function
scal:
    .cfi_startproc
    # RDI = n (long), XMM0 = a (double), RSI = x (double*)
    mov     %rdi, %rcx                # copy n to rcx for loop counter
    test    %rcx, %rcx
    jle     .Lend                     # n <= 0 (should not happen per spec, but safe)
    vbroadcastsd %xmm0, %ymm0         # broadcast scalar a to all 4 lanes of ymm0

    cmp     $4, %rcx
    jl      .Lscalar                  # if n < 4, skip vector loop

.Lvector:
    vmovupd (%rsi), %ymm1             # load 4 doubles (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1       # ymm1 = a * ymm1
    vmovupd %ymm1, (%rsi)             # store back
    add     $32, %rsi                 # advance pointer by 4*8 bytes
    sub     $4, %rcx                  # decrease count by 4
    cmp     $4, %rcx
    jge     .Lvector

    test    %rcx, %rcx
    je      .Lend

.Lscalar:
    # rcx contains 1, 2, or 3 remaining elements
.Lscalar_loop:
    vmovsd  (%rsi), %xmm1             # load one double
    vmulsd  %xmm0, %xmm1, %xmm1       # multiply by a (lower 64 bits of xmm0)
    vmovsd  %xmm1, (%rsi)             # store back
    add     $8, %rsi
    dec     %rcx
    jne     .Lscalar_loop

.Lend:
    vzeroupper                        # clear upper YMM state for ABI compatibility
    ret
    .cfi_endproc
.size scal, .-scal
