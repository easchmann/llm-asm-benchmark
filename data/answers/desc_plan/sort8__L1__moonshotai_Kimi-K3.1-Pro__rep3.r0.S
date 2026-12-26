    /*
     * In-register compare-exchange stage.
     *
     * reg contains the original values O.  YMM2 receives the permuted
     * partners P.  vpcmpgtq produces C = (O > P), signed by qword.
     *
     * For a lane wanting min(O,P), the selection mask is C.
     * For a lane wanting max(O,P), the selection mask is ~C.
     * The direction constant is therefore zero on min lanes and all-ones
     * on max lanes.  The final operation selects P where the mask is set:
     *
     *     result = O ^ ((O ^ P) & selection_mask)
     */
    .macro CE_INTRA reg, perm, dirs
    vpermq      $\perm, \reg, %ymm2
    vpcmpgtq    %ymm2, \reg, %ymm4
    vpxor       %ymm2, \reg, %ymm6
    vpxor       \dirs(%rip), %ymm4, %ymm5
    vpand       %ymm5, %ymm6, %ymm6
    vpxor       %ymm6, \reg, \reg
    .endm

    .text
    .globl sort8
    .type sort8, @function
sort8:
    /* Also handle nonpositive out-of-contract sizes without memory access. */
    testq       %rdi, %rdi
    jle         .Lreturn

    /* vector_end = a + 8 * (n & ~7) */
    movq        %rdi, %rax
    andq        $-8, %rax
    leaq        (%rsi,%rax,8), %rdx

    cmpq        %rdx, %rsi
    je          .Ltail_setup

.Lgroup_loop:
    /* YMM0 = elements 0..3, YMM1 = elements 4..7. */
    vmovdqu     0(%rsi), %ymm0
    vmovdqu     32(%rsi), %ymm1

    /*
     * Stage 1:
     *   (0,1) ascending,  (2,3) descending
     *   (4,5) ascending,  (6,7) descending
     * Partner permutation: [1,0,3,2].
     */
    CE_INTRA    %ymm0, 0xB1, .Ldirs_stage1
    CE_INTRA    %ymm1, 0xB1, .Ldirs_stage1

    /*
     * Stage 2:
     *   (0,2), (1,3) ascending
     *   (4,6), (5,7) descending
     * Partner permutation: [2,3,0,1].
     */
    CE_INTRA    %ymm0, 0x4E, .Ldirs_dist2_asc
    CE_INTRA    %ymm1, 0x4E, .Ldirs_dist2_desc

    /*
     * Stage 3:
     *   (0,1), (2,3) ascending
     *   (4,5), (6,7) descending
     */
    CE_INTRA    %ymm0, 0xB1, .Ldirs_dist1_asc
    CE_INTRA    %ymm1, 0xB1, .Ldirs_dist1_desc

    /*
     * Stage 4: (0,4), (1,5), (2,6), (3,7), all ascending.
     *
     * C = (old_low > old_high), T = (old_low ^ old_high) & C.
     * Then old_low ^ T is the minimum and old_high ^ T is the maximum.
     * Both results are formed before either original operand is replaced.
     */
    vpcmpgtq    %ymm1, %ymm0, %ymm4
    vpxor       %ymm1, %ymm0, %ymm6
    vpand       %ymm4, %ymm6, %ymm6
    vpxor       %ymm6, %ymm0, %ymm2
    vpxor       %ymm6, %ymm1, %ymm3
    vmovdqa     %ymm2, %ymm0
    vmovdqa     %ymm3, %ymm1

    /* Stage 5: distance-two compare-exchanges, all ascending. */
    CE_INTRA    %ymm0, 0x4E, .Ldirs_dist2_asc
    CE_INTRA    %ymm1, 0x4E, .Ldirs_dist2_asc

    /* Stage 6: adjacent compare-exchanges, all ascending. */
    CE_INTRA    %ymm0, 0xB1, .Ldirs_dist1_asc
    CE_INTRA    %ymm1, 0xB1, .Ldirs_dist1_asc

    vmovdqu     %ymm0, 0(%rsi)
    vmovdqu     %ymm1, 32(%rsi)

    addq        $64, %rsi
    cmpq        %rdx, %rsi
    jne         .Lgroup_loop

.Ltail_setup:
    /*
     * Defensive scalar path for an out-of-contract remainder.
     * Valid inputs always have (n & 7) == 0.
     */
    movq        %rdi, %rcx
    andq        $7, %rcx
    je          .Lreturn

    /* Insertion sort of the remaining RCX elements at RSI. */
    movq        $1, %r8
    cmpq        %rcx, %r8
    jge         .Lreturn

.Ltail_outer:
    movq        (%rsi,%r8,8), %r10       /* key = a[i] */
    movq        %r8, %r9                 /* j = i */

.Ltail_inner:
    testq       %r9, %r9
    je          .Ltail_insert

    movq        -8(%rsi,%r9,8), %r11     /* previous element */
    cmpq        %r10, %r11
    jle         .Ltail_insert            /* stop if previous <= key */

    movq        %r11, (%rsi,%r9,8)
    decq        %r9
    jmp         .Ltail_inner

.Ltail_insert:
    movq        %r10, (%rsi,%r9,8)
    incq        %r8
    cmpq        %rcx, %r8
    jl          .Ltail_outer

.Lreturn:
    vzeroupper
    ret
    .size sort8, .-sort8

    /*
     * Direction constants, in qword-lane order 0,1,2,3.
     * Zero denotes a minimum-output lane; -1 denotes a maximum-output lane.
     */
    .section .rodata
    .p2align 5
.Ldirs_stage1:
    .quad       0, -1, -1, 0

.Ldirs_dist2_asc:
    .quad       0, 0, -1, -1

.Ldirs_dist2_desc:
    .quad       -1, -1, 0, 0

.Ldirs_dist1_asc:
    .quad       0, -1, 0, -1

.Ldirs_dist1_desc:
    .quad       -1, 0, -1, 0

    .section .note.GNU-stack,"",@progbits
