    .text
    .globl  prefix_sum
    .type   prefix_sum, @function
    .p2align 4
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    xorl    %ecx, %ecx              # i = 0
    movq    %rdi, %r8               # r8 = n rounded down to multiple of 4
    andq    $-4, %r8
    vpxor   %ymm6, %ymm6, %ymm6     # running total s = 0 (all 4 lanes)
    vpxor   %ymm7, %ymm7, %ymm7     # zero constant for blends

    cmpq    %r8, %rcx
    jae     .Ltail_setup

    .p2align 4
.Lvec_loop:                         # process a[i..i+3] = [w, x, y, z]
    vmovdqu (%rsi, %rcx, 8), %ymm0  # [w, x, y, z]
    vpermq  $0x90, %ymm0, %ymm1     # [_, w, x, y]
    vpblendd $0x03, %ymm7, %ymm1, %ymm1   # [0, w, x, y]
    vpaddq  %ymm1, %ymm0, %ymm0     # [w, w+x, x+y, y+z]
    vpermq  $0x40, %ymm0, %ymm1     # [_, _, w, w+x]
    vpblendd $0x0F, %ymm7, %ymm1, %ymm1   # [0, 0, w, w+x]
    vpaddq  %ymm1, %ymm0, %ymm0     # [w, w+x, w+x+y, w+x+y+z]
    vpaddq  %ymm6, %ymm0, %ymm0     # add carried running total
    vmovdqu %ymm0, (%rdx, %rcx, 8)  # store out[i..i+3]
    vpermq  $0xFF, %ymm0, %ymm6     # broadcast lane 3 -> new s in all lanes
    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvec_loop

.Ltail_setup:
    vmovq   %xmm6, %rax             # scalar running sum s (lane 0)
    cmpq    %rdi, %rcx
    jae     .Ldone

.Lscalar_loop:                      # remaining n mod 4 elements
    addq    (%rsi, %rcx, 8), %rax
    movq    %rax, (%rdx, %rcx, 8)
    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar_loop

.Ldone:
    vzeroupper
    ret
    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
