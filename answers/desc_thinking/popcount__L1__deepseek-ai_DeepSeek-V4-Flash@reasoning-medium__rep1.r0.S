.text
.globl popcount
popcount:
    # rdi = n, rsi = a, rdx = counts
    mov     %rdi, %rax
    shr     $2, %rax          # blocks = n/4
    mov     %rax, %rcx        # loop counter for vector part
    shl     $2, %rax          # 4 * blocks
    sub     %rax, %rdi        # remainder (0..3)

    test    %rcx, %rcx
    jz      .L_scalar_loop

    # Load the six masks
    vmovdqa .L_mask1(%rip), %ymm1
    vmovdqa .L_mask2(%rip), %ymm2
    vmovdqa .L_mask3(%rip), %ymm3
    vmovdqa .L_mask4(%rip), %ymm4
    vmovdqa .L_mask5(%rip), %ymm5
    vmovdqa .L_mask6(%rip), %ymm6

.L_vector_loop:
    vmovdqu (%rsi), %ymm0         # load 4 unsigned long

    # step 1: x = (x & mask1) + ((x>>1) & mask1)
    vpsrlq  $1, %ymm0, %ymm7
    vpand   %ymm1, %ymm7, %ymm7
    vpand   %ymm1, %ymm0, %ymm0
    vpaddq  %ymm0, %ymm7, %ymm0

    # step 2: x = (x & mask2) + ((x>>2) & mask2)
    vpsrlq  $2, %ymm0, %ymm7
    vpand   %ymm2, %ymm7, %ymm7
    vpand   %ymm2, %ymm0, %ymm0
    vpaddq  %ymm0, %ymm7, %ymm0

    # step 3: x = (x & mask3) + ((x>>4) & mask3)
    vpsrlq  $4, %ymm0, %ymm7
    vpand   %ymm3, %ymm7, %ymm7
    vpand   %ymm3, %ymm0, %ymm0
    vpaddq  %ymm0, %ymm7, %ymm0

    # step 4: x = (x & mask4) + ((x>>8) & mask4)
    vpsrlq  $8, %ymm0, %ymm7
    vpand   %ymm4, %ymm7, %ymm7
    vpand   %ymm4, %ymm0, %ymm0
    vpaddq  %ymm0, %ymm7, %ymm0

    # step 5: x = (x & mask5) + ((x>>16) & mask5)
    vpsrlq  $16, %ymm0, %ymm7
    vpand   %ymm5, %ymm7, %ymm7
    vpand   %ymm5, %ymm0, %ymm0
    vpaddq  %ymm0, %ymm7, %ymm0

    # step 6: x = (x & mask6) + ((x>>32) & mask6)
    vpsrlq  $32, %ymm0, %ymm7
    vpand   %ymm6, %ymm7, %ymm7
    vpand   %ymm6, %ymm0, %ymm0
    vpaddq  %ymm0, %ymm7, %ymm0

    vmovdqu %ymm0, (%rdx)         # store 4 counts
    addq    $32, %rsi
    addq    $32, %rdx
    dec     %rcx
    jnz     .L_vector_loop

.L_scalar_loop:
    test    %rdi, %rdi
    jz      .L_done
    popcnt  (%rsi), %rax
    mov     %rax, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jmp     .L_scalar_loop

.L_done:
    ret

.section .rodata
.balign 32
.L_mask1:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
.L_mask2:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
.L_mask3:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
.L_mask4:
    .quad 0x00FF00FF00FF00FF
    .quad 0x00FF00FF00FF00FF
    .quad 0x00FF00FF00FF00FF
    .quad 0x00FF00FF00FF00FF
.L_mask5:
    .quad 0x0000FFFF0000FFFF
    .quad 0x0000FFFF0000FFFF
    .quad 0x0000FFFF0000FFFF
    .quad 0x0000FFFF0000FFFF
.L_mask6:
    .quad 0x00000000FFFFFFFF
    .quad 0x00000000FFFFFFFF
    .quad 0x00000000FFFFFFFF
    .quad 0x00000000FFFFFFFF
