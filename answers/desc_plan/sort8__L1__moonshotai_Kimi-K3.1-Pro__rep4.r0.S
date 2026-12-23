    .text
    .globl sort8
    .type sort8, @function
    .p2align 4
sort8:
    /* Reject nonpositive sizes and sizes containing no complete group. */
    testq   %rdi, %rdi
    jle     .Lreturn
    shrq    $3, %rdi
    jz      .Lreturn

    /* Direction masks: zero selects a minimum, -1 selects a maximum. */
    vmovdqa .Ldir_first(%rip), %ymm6
    vmovdqa .Ldir_dist2(%rip), %ymm7
    vmovdqa .Ldir_adjacent(%rip), %ymm8

.Lgroup_loop:
    vmovdqu 0(%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    /* A: compare-exchange adjacent lanes, directions min,max,max,min. */
    vpermq   $0xb1, %ymm0, %ymm2
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpxor    %ymm6, %ymm3, %ymm3
    vpxor    %ymm2, %ymm0, %ymm4
    vpand    %ymm3, %ymm4, %ymm4
    vpxor    %ymm4, %ymm0, %ymm0

    /* B: compare-exchange adjacent lanes, directions min,max,max,min. */
    vpermq   $0xb1, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpxor    %ymm6, %ymm3, %ymm3
    vpxor    %ymm2, %ymm1, %ymm4
    vpand    %ymm3, %ymm4, %ymm4
    vpxor    %ymm4, %ymm1, %ymm1

    /* A: distance-2 stage, directions min,min,max,max. */
    vpermq   $0x4e, %ymm0, %ymm2
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpxor    %ymm7, %ymm3, %ymm3
    vpxor    %ymm2, %ymm0, %ymm4
    vpand    %ymm3, %ymm4, %ymm4
    vpxor    %ymm4, %ymm0, %ymm0

    /* B: distance-2 stage, directions min,min,max,max. */
    vpermq   $0x4e, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpxor    %ymm7, %ymm3, %ymm3
    vpxor    %ymm2, %ymm1, %ymm4
    vpand    %ymm3, %ymm4, %ymm4
    vpxor    %ymm4, %ymm1, %ymm1

    /* A: ascending adjacent stage, completing a four-element sort. */
    vpermq   $0xb1, %ymm0, %ymm2
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpxor    %ymm8, %ymm3, %ymm3
    vpxor    %ymm2, %ymm0, %ymm4
    vpand    %ymm3, %ymm4, %ymm4
    vpxor    %ymm4, %ymm0, %ymm0

    /* B: ascending adjacent stage, completing a four-element sort. */
    vpermq   $0xb1, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpxor    %ymm8, %ymm3, %ymm3
    vpxor    %ymm2, %ymm1, %ymm4
    vpand    %ymm3, %ymm4, %ymm4
    vpxor    %ymm4, %ymm1, %ymm1

    /* Make B descending, then put min(A,B) in A and max(A,B) in B. */
    vpermq   $0x1b, %ymm1, %ymm1
    vpcmpgtq %ymm1, %ymm0, %ymm3
    vpxor    %ymm1, %ymm0, %ymm4
    vpand    %ymm3, %ymm4, %ymm4
    vpxor    %ymm4, %ymm0, %ymm0
    vpxor    %ymm4, %ymm1, %ymm1

    /* Merge: A distance-2 stage. */
    vpermq   $0x4e, %ymm0, %ymm2
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpxor    %ymm7, %ymm3, %ymm3
    vpxor    %ymm2, %ymm0, %ymm4
    vpand    %ymm3, %ymm4, %ymm4
    vpxor    %ymm4, %ymm0, %ymm0

    /* Merge: B distance-2 stage. */
    vpermq   $0x4e, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpxor    %ymm7, %ymm3, %ymm3
    vpxor    %ymm2, %ymm1, %ymm4
    vpand    %ymm3, %ymm4, %ymm4
    vpxor    %ymm4, %ymm1, %ymm1

    /* Merge: A ascending adjacent stage. */
    vpermq   $0xb1, %ymm0, %ymm2
    vpcmpgtq %ymm2, %ymm0, %ymm3
    vpxor    %ymm8, %ymm3, %ymm3
    vpxor    %ymm2, %ymm0, %ymm4
    vpand    %ymm3, %ymm4, %ymm4
    vpxor    %ymm4, %ymm0, %ymm0

    /* Merge: B ascending adjacent stage. */
    vpermq   $0xb1, %ymm1, %ymm2
    vpcmpgtq %ymm2, %ymm1, %ymm3
    vpxor    %ymm8, %ymm3, %ymm3
    vpxor    %ymm2, %ymm1, %ymm4
    vpand    %ymm3, %ymm4, %ymm4
    vpxor    %ymm4, %ymm1, %ymm1

    vmovdqu %ymm0, 0(%rsi)
    vmovdqu %ymm1, 32(%rsi)

    addq    $64, %rsi
    decq    %rdi
    jne     .Lgroup_loop

    vzeroupper
.Lreturn:
    ret
    .size sort8, .-sort8

    .section .rodata
    .p2align 5
.Ldir_first:
    .quad   0, -1, -1, 0
.Ldir_dist2:
    .quad   0, 0, -1, -1
.Ldir_adjacent:
    .quad   0, -1, 0, -1

    .section .note.GNU-stack,"",@progbits
