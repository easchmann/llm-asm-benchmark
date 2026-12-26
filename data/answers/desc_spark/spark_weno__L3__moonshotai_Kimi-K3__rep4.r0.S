    .text
    .p2align 4
    .globl spark_weno
    .type spark_weno, @function
spark_weno:
    movq    %rsi, %r9               /* stencil pointer for s0 */
    movq    %rcx, %r10              /* qm pointer for cell i */
    movq    %r8, %r11               /* qp pointer for cell i */

.Lcell_loop:
    movsd   (%rdx), %xmm7           /* flat[i] */
    xorl    %eax, %eax              /* 8 * variable index */

.Lvariable_loop:
    /* Consecutive cells are 7 doubles = 56 bytes apart. */
    movsd     0(%r9,%rax), %xmm2    /* s0 */
    movsd    56(%r9,%rax), %xmm3    /* s1 */
    movsd   112(%r9,%rax), %xmm4    /* s2 */
    movsd   168(%r9,%rax), %xmm5    /* s3 */
    movsd   224(%r9,%rax), %xmm6    /* s4 */

    /* b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2 */
    movapd  %xmm2, %xmm8
    movapd  %xmm3, %xmm11
    mulsd   .Ltwo(%rip), %xmm11
    subsd   %xmm11, %xmm8
    addsd   %xmm4, %xmm8
    mulsd   %xmm8, %xmm8
    mulsd   .Lthirteen_twelfths(%rip), %xmm8

    movapd  %xmm3, %xmm11
    mulsd   .Lfour(%rip), %xmm11
    movapd  %xmm2, %xmm10
    subsd   %xmm11, %xmm10
    movapd  %xmm4, %xmm11
    mulsd   .Lthree(%rip), %xmm11
    addsd   %xmm11, %xmm10
    mulsd   %xmm10, %xmm10
    mulsd   .Lquarter(%rip), %xmm10
    addsd   %xmm10, %xmm8

    /* b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2 */
    movapd  %xmm3, %xmm9
    movapd  %xmm4, %xmm11
    mulsd   .Ltwo(%rip), %xmm11
    subsd   %xmm11, %xmm9
    addsd   %xmm5, %xmm9
    mulsd   %xmm9, %xmm9
    mulsd   .Lthirteen_twelfths(%rip), %xmm9

    movapd  %xmm3, %xmm11
    subsd   %xmm5, %xmm11
    mulsd   %xmm11, %xmm11
    mulsd   .Lquarter(%rip), %xmm11
    addsd   %xmm11, %xmm9

    /* b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2 */
    movapd  %xmm4, %xmm10
    movapd  %xmm5, %xmm11
    mulsd   .Ltwo(%rip), %xmm11
    subsd   %xmm11, %xmm10
    addsd   %xmm6, %xmm10
    mulsd   %xmm10, %xmm10
    mulsd   .Lthirteen_twelfths(%rip), %xmm10

    movapd  %xmm4, %xmm11
    mulsd   .Lthree(%rip), %xmm11
    movapd  %xmm5, %xmm12
    mulsd   .Lfour(%rip), %xmm12
    subsd   %xmm12, %xmm11
    addsd   %xmm6, %xmm11
    mulsd   %xmm11, %xmm11
    mulsd   .Lquarter(%rip), %xmm11
    addsd   %xmm11, %xmm10

    /* tau = |b1-b3| */
    movapd  %xmm8, %xmm11
    subsd   %xmm10, %xmm11
    andpd   .Labs_mask(%rip), %xmm11

    /* c1 = 1 + tau/(b1+1e-36) */
    movapd  %xmm11, %xmm15
    movapd  %xmm8, %xmm12
    addsd   .Lepsilon(%rip), %xmm12
    divsd   %xmm12, %xmm15
    addsd   .Lone(%rip), %xmm15
    movapd  %xmm15, %xmm12

    /* c2 = 1 + tau/(b2+1e-36) */
    movapd  %xmm11, %xmm15
    movapd  %xmm9, %xmm13
    addsd   .Lepsilon(%rip), %xmm13
    divsd   %xmm13, %xmm15
    addsd   .Lone(%rip), %xmm15
    movapd  %xmm15, %xmm13

    /* c3 = 1 + tau/(b3+1e-36) */
    movapd  %xmm11, %xmm15
    movapd  %xmm10, %xmm14
    addsd   .Lepsilon(%rip), %xmm14
    divsd   %xmm14, %xmm15
    addsd   .Lone(%rip), %xmm15
    movapd  %xmm15, %xmm14

    /* Right-face weight denominator: 0.1*c1 + 0.6*c2 + 0.3*c3 */
    movapd  %xmm12, %xmm15
    mulsd   .Lzero_one(%rip), %xmm15
    movapd  %xmm13, %xmm11
    mulsd   .Lzero_six(%rip), %xmm11
    addsd   %xmm11, %xmm15
    movapd  %xmm14, %xmm11
    mulsd   .Lzero_three(%rip), %xmm11
    addsd   %xmm11, %xmm15

    /* Right candidate 1: (2*s0 - 7*s1 + 11*s2)/6 */
    movapd  %xmm2, %xmm8
    mulsd   .Ltwo(%rip), %xmm8
    movapd  %xmm3, %xmm11
    mulsd   .Lseven(%rip), %xmm11
    subsd   %xmm11, %xmm8
    movapd  %xmm4, %xmm11
    mulsd   .Leleven(%rip), %xmm11
    addsd   %xmm11, %xmm8
    mulsd   .Lone_sixth(%rip), %xmm8
    mulsd   %xmm12, %xmm8
    mulsd   .Lzero_one(%rip), %xmm8

    /* Right candidate 2: (-s1 + 5*s2 + 2*s3)/6 */
    movapd  %xmm4, %xmm9
    mulsd   .Lfive(%rip), %xmm9
    subsd   %xmm3, %xmm9
    movapd  %xmm5, %xmm11
    mulsd   .Ltwo(%rip), %xmm11
    addsd   %xmm11, %xmm9
    mulsd   .Lone_sixth(%rip), %xmm9
    mulsd   %xmm13, %xmm9
    mulsd   .Lzero_six(%rip), %xmm9
    addsd   %xmm9, %xmm8

    /* Right candidate 3: (2*s2 + 5*s3 - s4)/6 */
    movapd  %xmm4, %xmm9
    mulsd   .Ltwo(%rip), %xmm9
    movapd  %xmm5, %xmm11
    mulsd   .Lfive(%rip), %xmm11
    addsd   %xmm11, %xmm9
    subsd   %xmm6, %xmm9
    mulsd   .Lone_sixth(%rip), %xmm9
    mulsd   %xmm14, %xmm9
    mulsd   .Lzero_three(%rip), %xmm9
    addsd   %xmm9, %xmm8

    divsd   %xmm15, %xmm8           /* normalized right face */

    /* Left-face weight denominator: 0.3*c1 + 0.6*c2 + 0.1*c3 */
    movapd  %xmm12, %xmm15
    mulsd   .Lzero_three(%rip), %xmm15
    movapd  %xmm13, %xmm11
    mulsd   .Lzero_six(%rip), %xmm11
    addsd   %xmm11, %xmm15
    movapd  %xmm14, %xmm11
    mulsd   .Lzero_one(%rip), %xmm11
    addsd   %xmm11, %xmm15

    /* Left candidate 1: (-s0 + 5*s1 + 2*s2)/6 */
    movapd  %xmm3, %xmm9
    mulsd   .Lfive(%rip), %xmm9
    subsd   %xmm2, %xmm9
    movapd  %xmm4, %xmm11
    mulsd   .Ltwo(%rip), %xmm11
    addsd   %xmm11, %xmm9
    mulsd   .Lone_sixth(%rip), %xmm9
    mulsd   %xmm12, %xmm9
    mulsd   .Lzero_three(%rip), %xmm9

    /* Left candidate 2: (2*s1 + 5*s2 - s3)/6 */
    movapd  %xmm3, %xmm10
    mulsd   .Ltwo(%rip), %xmm10
    movapd  %xmm4, %xmm11
    mulsd   .Lfive(%rip), %xmm11
    addsd   %xmm11, %xmm10
    subsd   %xmm5, %xmm10
    mulsd   .Lone_sixth(%rip), %xmm10
    mulsd   %xmm13, %xmm10
    mulsd   .Lzero_six(%rip), %xmm10
    addsd   %xmm10, %xmm9

    /* Left candidate 3: (11*s2 - 7*s3 + 2*s4)/6 */
    movapd  %xmm4, %xmm10
    mulsd   .Leleven(%rip), %xmm10
    movapd  %xmm5, %xmm11
    mulsd   .Lseven(%rip), %xmm11
    subsd   %xmm11, %xmm10
    movapd  %xmm6, %xmm11
    mulsd   .Ltwo(%rip), %xmm11
    addsd   %xmm11, %xmm10
    mulsd   .Lone_sixth(%rip), %xmm10
    mulsd   %xmm14, %xmm10
    mulsd   .Lzero_one(%rip), %xmm10
    addsd   %xmm10, %xmm9

    divsd   %xmm15, %xmm9           /* normalized left face */

    /* right = flat*right + (1-flat)*s2 */
    mulsd   %xmm7, %xmm8
    movapd  .Lone(%rip), %xmm11
    subsd   %xmm7, %xmm11
    mulsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm8

    /* left = flat*left + (1-flat)*s2 */
    mulsd   %xmm7, %xmm9
    movapd  .Lone(%rip), %xmm11
    subsd   %xmm7, %xmm11
    mulsd   %xmm4, %xmm11
    addsd   %xmm11, %xmm9

    /* Reset both faces if (right-s2)*(s2-left) <= 0. */
    movapd  %xmm8, %xmm10
    subsd   %xmm4, %xmm10
    movapd  %xmm4, %xmm11
    subsd   %xmm9, %xmm11
    mulsd   %xmm11, %xmm10
    xorpd   %xmm11, %xmm11
    ucomisd %xmm11, %xmm10
    jbe     .Lforce_center_value
    jmp     .Lapply_bounds

.Lforce_center_value:
    movapd  %xmm4, %xmm8
    movapd  %xmm4, %xmm9

.Lapply_bounds:
    testq   %rax, %rax              /* variable 0: density */
    je      .Lbound_density
    cmpq    $32, %rax               /* variable 4: pressure */
    je      .Lbound_pressure
    jmp     .Lstore_variable

.Lbound_density:
    maxsd   %xmm0, %xmm8
    maxsd   %xmm0, %xmm9
    jmp     .Lstore_variable

.Lbound_pressure:
    maxsd   %xmm1, %xmm8
    maxsd   %xmm1, %xmm9

.Lstore_variable:
    movsd   %xmm9, (%r10,%rax)      /* qm[7*i+v] = left */
    movsd   %xmm8, (%r11,%rax)      /* qp[7*i+v] = right */

    addq    $8, %rax
    cmpq    $56, %rax
    jb      .Lvariable_loop

    addq    $56, %r9
    addq    $56, %r10
    addq    $56, %r11
    addq    $8, %rdx
    decq    %rdi
    jne     .Lcell_loop

    ret
    .size spark_weno, .-spark_weno

    .section .rodata
    .p2align 3
.Lthirteen_twelfths:
    .double 1.0833333333333333333333333333333333333
.Lquarter:
    .double 0.25
.Ltwo:
    .double 2.0
.Lthree:
    .double 3.0
.Lfour:
    .double 4.0
.Lfive:
    .double 5.0
.Lseven:
    .double 7.0
.Leleven:
    .double 11.0
.Lone_sixth:
    .double 0.1666666666666666666666666666666666667
.Lepsilon:
    .double 1.0e-36
.Lone:
    .double 1.0
.Lzero_one:
    .double 0.1
.Lzero_six:
    .double 0.6
.Lzero_three:
    .double 0.3
    .p2align 4
.Labs_mask:
    .quad   0x7fffffffffffffff, 0x7fffffffffffffff

    .section .note.GNU-stack,"",@progbits
