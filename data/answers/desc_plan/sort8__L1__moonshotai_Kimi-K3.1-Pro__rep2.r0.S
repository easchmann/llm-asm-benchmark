    .text
    .p2align 4
    .globl sort8
    .type sort8, @function
sort8:
    movq    %rdi, %rcx
    shrq    $3, %rcx
    movq    %rsi, %rdx
    jz      .Lsort8_done

    .p2align 4
.Lsort8_loop:
    vmovdqu (%rdx), %ymm0
    vmovdqu 32(%rdx), %ymm1

    /* Stage 1: k = 2, j = 1.  Partners are 1,0,3,2. */
    vpermq  $0xb1, %ymm0, %ymm2
    vpermq  $0xb1, %ymm1, %ymm3
    vpcmpgtq %ymm2, %ymm0, %ymm4
    vpcmpgtq %ymm3, %ymm1, %ymm5
    vpxor   .Ldir_mMMm(%rip), %ymm4, %ymm4
    vpxor   .Ldir_mMMm(%rip), %ymm5, %ymm5
    vpblendvb %ymm4, %ymm2, %ymm0, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm1, %ymm7
    vmovdqa %ymm6, %ymm0
    vmovdqa %ymm7, %ymm1

    /* Stage 2: k = 4, j = 2.  Partners are 2,3,0,1. */
    vpermq  $0x4e, %ymm0, %ymm2
    vpermq  $0x4e, %ymm1, %ymm3
    vpcmpgtq %ymm2, %ymm0, %ymm4
    vpcmpgtq %ymm3, %ymm1, %ymm5
    vpxor   .Ldir_mmMM(%rip), %ymm4, %ymm4
    vpxor   .Ldir_MMmm(%rip), %ymm5, %ymm5
    vpblendvb %ymm4, %ymm2, %ymm0, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm1, %ymm7
    vmovdqa %ymm6, %ymm0
    vmovdqa %ymm7, %ymm1

    /* Stage 3: k = 4, j = 1. */
    vpermq  $0xb1, %ymm0, %ymm2
    vpermq  $0xb1, %ymm1, %ymm3
    vpcmpgtq %ymm2, %ymm0, %ymm4
    vpcmpgtq %ymm3, %ymm1, %ymm5
    vpxor   .Ldir_mMmM(%rip), %ymm4, %ymm4
    vpxor   .Ldir_MmMm(%rip), %ymm5, %ymm5
    vpblendvb %ymm4, %ymm2, %ymm0, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm1, %ymm7
    vmovdqa %ymm6, %ymm0
    vmovdqa %ymm7, %ymm1

    /* Stage 4: k = 8, j = 4.  Exchange the two register halves. */
    vmovdqa %ymm1, %ymm2
    vmovdqa %ymm0, %ymm3
    vpcmpgtq %ymm2, %ymm0, %ymm4
    vpcmpgtq %ymm3, %ymm1, %ymm5
    vpxor   .Ldir_mmmm(%rip), %ymm4, %ymm4
    vpxor   .Ldir_MMMM(%rip), %ymm5, %ymm5
    vpblendvb %ymm4, %ymm2, %ymm0, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm1, %ymm7
    vmovdqa %ymm6, %ymm0
    vmovdqa %ymm7, %ymm1

    /* Stage 5: k = 8, j = 2. */
    vpermq  $0x4e, %ymm0, %ymm2
    vpermq  $0x4e, %ymm1, %ymm3
    vpcmpgtq %ymm2, %ymm0, %ymm4
    vpcmpgtq %ymm3, %ymm1, %ymm5
    vpxor   .Ldir_mmMM(%rip), %ymm4, %ymm4
    vpxor   .Ldir_mmMM(%rip), %ymm5, %ymm5
    vpblendvb %ymm4, %ymm2, %ymm0, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm1, %ymm7
    vmovdqa %ymm6, %ymm0
    vmovdqa %ymm7, %ymm1

    /* Stage 6: k = 8, j = 1. */
    vpermq  $0xb1, %ymm0, %ymm2
    vpermq  $0xb1, %ymm1, %ymm3
    vpcmpgtq %ymm2, %ymm0, %ymm4
    vpcmpgtq %ymm3, %ymm1, %ymm5
    vpxor   .Ldir_mMmM(%rip), %ymm4, %ymm4
    vpxor   .Ldir_mMmM(%rip), %ymm5, %ymm5
    vpblendvb %ymm4, %ymm2, %ymm0, %ymm6
    vpblendvb %ymm5, %ymm3, %ymm1, %ymm7
    vmovdqa %ymm6, %ymm0
    vmovdqa %ymm7, %ymm1

    vmovdqu %ymm0, (%rdx)
    vmovdqu %ymm1, 32(%rdx)
    addq    $64, %rdx
    decq    %rcx
    jnz     .Lsort8_loop

.Lsort8_done:
    vzeroupper
    ret
    .size sort8, .-sort8

    .section .rodata,"a",@progbits
    .p2align 5
/* m denotes selection of min(x,y); M denotes selection of max(x,y). */
.Ldir_mMMm:
    .quad   0, -1, -1, 0
.Ldir_mmMM:
    .quad   0, 0, -1, -1
.Ldir_MMmm:
    .quad   -1, -1, 0, 0
.Ldir_mMmM:
    .quad   0, -1, 0, -1
.Ldir_MmMm:
    .quad   -1, 0, -1, 0
.Ldir_mmmm:
    .quad   0, 0, 0, 0
.Ldir_MMMM:
    .quad   -1, -1, -1, -1

    .section .note.GNU-stack,"",@progbits
