// sort8.S -- Sort an array of 64-bit signed integers in place, one group of
// 8 elements at a time, using a fixed 19-comparator sorting network.
//
// GNU assembler (preprocessed .S), AT&T syntax, x86-64 Linux, System V ABI.
// Uses only VEX-128 (AVX) instructions: vpcmpgtq, vblendvps, vmovq, vmovdqa.
//
// void sort8(long n, long *a)
//   n: number of elements, a positive multiple of 8
//   a: array to sort in place

    .text
    .p2align 4
    .globl sort8
    .type  sort8, @function

// ------------------------------------------------------------------
// CE i, j  --  compare-exchange of "registers" v[i], v[j] (i < j):
//   if v[i] > v[j] (signed 64-bit), swap them.
//
// Registers holding values: XMM0..XMM7 hold v0..v7 (low qword).
//   XMM8  = comparison mask scratch
//   XMM9  = min scratch
//   XMM10 = max scratch
//
// vpcmpgtq produces per-qword masks of all-zeros / all-ones, so at
// dword granularity (vblendvps) both dwords of a lane carry the same
// pattern and the blend is exactly a 64-bit select.
//
// AT&T operand order notes:
//   vpcmpgtq  s2, s1, d   ->  d = (s1 > s2)   (signed, per qword)
//   vblendvps m,  s2, s1, d ->  d = m ? s2 : s1
// ------------------------------------------------------------------
.macro CE i, j
    vpcmpgtq  %xmm\j, %xmm\i, %xmm8          // mask = (v\i > v\j) ? ones : 0
    vblendvps %xmm8, %xmm\j, %xmm\i, %xmm9   // min  = mask ? v\j : v\i
    vblendvps %xmm8, %xmm\i, %xmm\j, %xmm10  // max  = mask ? v\i : v\j
    vmovdqa   %xmm9,  %xmm\i                 // v\i = min
    vmovdqa   %xmm10, %xmm\j                 // v\j = max
.endm

sort8:
    // n in %rdi, a in %rsi
    movq    %rdi, %rdx          // n
    shrq    $3,   %rdx          // group count = n / 8 (exact: multiple of 8, >= 1)

    // %rsi = byte address of the current group's first element.
.Lgroup:
    vmovq   0(%rsi),  %xmm0     // v0
    vmovq   8(%rsi),  %xmm1     // v1
    vmovq   16(%rsi), %xmm2     // v2
    vmovq   24(%rsi), %xmm3     // v3
    vmovq   32(%rsi), %xmm4     // v4
    vmovq   40(%rsi), %xmm5     // v5
    vmovq   48(%rsi), %xmm6     // v6
    vmovq   56(%rsi), %xmm7     // v7

    // 19-comparator sorting network, in the exact NET order
    // (order matters for correctness of the network).
    CE 0, 1
    CE 2, 3
    CE 4, 5
    CE 6, 7
    CE 0, 2
    CE 1, 3
    CE 4, 6
    CE 5, 7
    CE 1, 2
    CE 5, 6
    CE 0, 4
    CE 3, 7
    CE 1, 5
    CE 2, 6
    CE 1, 4
    CE 3, 6
    CE 2, 4
    CE 3, 5
    CE 3, 4

    vmovq   %xmm0, 0(%rsi)
    vmovq   %xmm1, 8(%rsi)
    vmovq   %xmm2, 16(%rsi)
    vmovq   %xmm3, 24(%rsi)
    vmovq   %xmm4, 32(%rsi)
    vmovq   %xmm5, 40(%rsi)
    vmovq   %xmm6, 48(%rsi)
    vmovq   %xmm7, 56(%rsi)

    addq    $64, %rsi           // advance to next group
    decq    %rdx
    jne     .Lgroup

    ret

    .size sort8, .-sort8
