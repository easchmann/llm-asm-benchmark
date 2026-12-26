.section .rodata
    .align 32
mask_low:
    .fill 32, 1, 0x0F
table:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

.section .text
    .globl popcount
    .type popcount, @function
popcount:
    # Save callee-saved YMM6 (used for lookup table)
    sub     $32, %rsp
    vmovdqu %ymm6, (%rsp)

    # Load constants
    vmovdqa mask_low(%rip), %ymm5      # 0x0F mask
    vmovdqa table(%rip), %ymm6         # nibble popcount table (duplicated for 256-bit)
    vpxor   %ymm4, %ymm4, %ymm4        # zero register

    # Compute loop counts
    mov     %rdi, %rcx                 # n
    shr     $2, %rcx                   # RCX = n / 4 (vector iterations)
    mov     %rdi, %r8
    and     $3, %r8                    # R8 = n % 4 (remainder count)

    test    %rcx, %rcx
    jz      remainder_loop

vector_loop:
    # Load 4 elements (32 bytes)
    vmovdqu (%rsi), %ymm0

    # Low nibbles
    vpand   %ymm5, %ymm0, %ymm1        # %ymm1 = low 4 bits of each byte

    # High nibbles: shift right 4 within each 16-bit word, then mask
    vmovdqa %ymm0, %ymm2
    vpsrlw  $4, %ymm2, %ymm2
    vpand   %ymm5, %ymm2, %ymm2        # %ymm2 = high 4 bits of each byte

    # Lookup popcount for each nibble
    vpshufb %ymm6, %ymm1, %ymm1        # popcount of low nibbles
    vpshufb %ymm6, %ymm2, %ymm2        # popcount of high nibbles

    # Sum nibble popcounts -> popcount per byte
    vpaddb  %ymm2, %ymm1, %ymm3

    # Horizontal sum: 8 bytes per 64-bit lane -> 16-bit result in each lane
    vpsadbw %ymm4, %ymm3, %ymm3

    # Store 4 results (each 64-bit, zero-extended from 16-bit)
    vmovdqu %ymm3, (%rdx)

    # Advance pointers
    add     $32, %rsi
    add     $32, %rdx

    dec     %rcx
    jnz     vector_loop

remainder_loop:
    test    %r8, %r8
    jz      done

rem_loop:
    mov     (%rsi), %r9                # load element
    xor     %r10, %r10                 # count = 0
    test    %r9, %r9
    jz      store_rem

pop_loop:
    inc     %r10
    lea     -1(%r9), %r11              # v - 1
    and     %r11, %r9                  # v &= v - 1
    jnz     pop_loop

store_rem:
    mov     %r10, (%rdx)               # store count
    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jnz     rem_loop

done:
    # Restore callee-saved YMM6
    vmovdqu (%rsp), %ymm6
    add     $32, %rsp

    vzeroupper
    ret

    .size popcount, .-popcount
