.section .rodata
.align 32
nibble_popcount:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

.align 32
mask_low:
    .fill 32, 1, 15

.section .text
.globl popcount
.type popcount, @function
popcount:
    # RDI = n (>=1), RSI = a, RDX = counts
    mov     %rdi, %rcx
    shr     $2, %rcx              # rcx = n / 4 (vector loop count)
    mov     %rdi, %r8
    and     $3, %r8               # r8  = n % 4 (scalar remainder)

    # Load vector constants
    vmovdqa nibble_popcount(%rip), %ymm1
    vmovdqa mask_low(%rip), %ymm2
    vpxor   %ymm4, %ymm4, %ymm4   # zero register for vpsadbw

    test    %rcx, %rcx
    jz      scalar_loop

vector_loop:
    vmovdqu (%rsi), %ymm0               # load 4× uint64
    vpand   %ymm2, %ymm0, %ymm5         # isolate low nibbles
    vpshufb %ymm5, %ymm1, %ymm5         # popcount low nibbles
    vpsrld  $4, %ymm0, %ymm3            # shift high nibbles down
    vpand   %ymm2, %ymm3, %ymm3         # isolate high nibbles
    vpshufb %ymm3, %ymm1, %ymm3         # popcount high nibbles
    vpaddb  %ymm3, %ymm5, %ymm5         # byte popcounts (0–8)
    vpsadbw %ymm4, %ymm5, %ymm5         # horizontal sum → 4× 64-bit counts
    vmovdqu %ymm5, (%rdx)               # store 4× long

    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     vector_loop

scalar_loop:
    test    %r8, %r8
    jz      done

    # SWAR constants (rdi is free after setup, use it for 0x0101…)
    movabs  $0x5555555555555555, %r9
    movabs  $0x3333333333333333, %r10
    movabs  $0x0F0F0F0F0F0F0F0F, %r11
    movabs  $0x0101010101010101, %rdi

scalar_iter:
    mov     (%rsi), %rax                # load uint64

    # Parallel SWAR popcount
    mov     %rax, %rcx
    shr     $1, %rcx
    and     %r9, %rcx
    sub     %rcx, %rax

    mov     %rax, %rcx
    shr     $2, %rcx
    and     %r10, %rax
    and     %r10, %rcx
    add     %rcx, %rax

    mov     %rax, %rcx
    shr     $4, %rcx
    add     %rcx, %rax
    and     %r11, %rax

    imul    %rdi, %rax                  # multiply by 0x0101010101010101
    shr     $56, %rax

    mov     %rax, (%rdx)                # store popcount

    add     $8, %rsi
    add     $8, %rdx
    dec     %r8
    jnz     scalar_iter

done:
    ret
