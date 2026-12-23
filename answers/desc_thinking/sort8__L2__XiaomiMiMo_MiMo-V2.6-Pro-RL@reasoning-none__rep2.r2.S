    .text
    .globl sort8
    .type sort8, @function

sort8:
    leaq    (%rsi,%rdi,8), %rcx
    cmpq    %rsi, %rcx
    je      .Lend

.Lloop:
    // Load 8 x 64-bit signed longs into 8 XMM registers (low 64-bit lane of each).
    vmovq   0(%rsi),  %xmm0
    vmovq   8(%rsi),  %xmm1
    vmovq   16(%rsi), %xmm2
    vmovq   24(%rsi), %xmm3
    vmovq   32(%rsi), %xmm4
    vmovq   40(%rsi), %xmm5
    vmovq   48(%rsi), %xmm6
    vmovq   56(%rsi), %xmm7

    // Bubble sort network: 28 compare-exchanges in 7 passes.
    // CS(i,j): vpminsq %xmm_j,%xmm_i,%xmm8 -> xmm8=min(i,j)
    //          vpmaxsq %xmm_j,%xmm_i,%xmm9 -> xmm9=max(i,j)
    //          vmovdqa %xmm8,%xmm_i -> xmm_i=min(i,j)
    //          vmovdqa %xmm9,%xmm_j -> xmm_j=max(i,j)

    // ---- Pass 0 (7 CS) ----
    vpminsq %xmm1,%xmm0,%xmm8 ; vpmaxsq %xmm1,%xmm0,%xmm9 ; vmovdqa %xmm8,%xmm0 ; vmovdqa %xmm9,%xmm1
    vpminsq %xmm2,%xmm1,%xmm8 ; vpmaxsq %xmm2,%xmm1,%xmm9 ; vmovdqa %xmm8,%xmm1 ; vmovdqa %xmm9,%xmm2
    vpminsq %xmm3,%xmm2,%xmm8 ; vpmaxsq %xmm3,%xmm2,%xmm9 ; vmovdqa %xmm8,%xmm2 ; vmovdqa %xmm9,%xmm3
    vpminsq %xmm4,%xmm3,%xmm8 ; vpmaxsq %xmm4,%xmm3,%xmm9 ; vmovdqa %xmm8,%xmm3 ; vmovdqa %xmm9,%xmm4
    vpminsq %xmm5,%xmm4,%xmm8 ; vpmaxsq %xmm5,%xmm4,%xmm9 ; vmovdqa %xmm8,%xmm4 ; vmovdqa %xmm9,%xmm5
    vpminsq %xmm6,%xmm5,%xmm8 ; vpmaxsq %xmm6,%xmm5,%xmm9 ; vmovdqa %xmm8,%xmm5 ; vmovdqa %xmm9,%xmm6
    vpminsq %xmm7,%xmm6,%xmm8 ; vpmaxsq %xmm7,%xmm6,%xmm9 ; vmovdqa %xmm8,%xmm6 ; vmovdqa %xmm9,%xmm7

    // ---- Pass 1 (6 CS) ----
    vpminsq %xmm1,%xmm0,%xmm8 ; vpmaxsq %xmm1,%xmm0,%xmm9 ; vmovdqa %xmm8,%xmm0 ; vmovdqa %xmm9,%xmm1
    vpminsq %xmm2,%xmm1,%xmm8 ; vpmaxsq %xmm2,%xmm1,%xmm9 ; vmovdqa %xmm8,%xmm1 ; vmovdqa %xmm9,%xmm2
    vpminsq %xmm3,%xmm2,%xmm8 ; vpmaxsq %xmm3,%xmm2,%xmm9 ; vmovdqa %xmm8,%xmm2 ; vmovdqa %xmm9,%xmm3
    vpminsq %xmm4,%xmm3,%xmm8 ; vpmaxsq %xmm4,%xmm3,%xmm9 ; vmovdqa %xmm8,%xmm3 ; vmovdqa %xmm9,%xmm4
    vpminsq %xmm5,%xmm4,%xmm8 ; vpmaxsq %xmm5,%xmm4,%xmm9 ; vmovdqa %xmm8,%xmm4 ; vmovdqa %xmm9,%xmm5
    vpminsq %xmm6,%xmm5,%xmm8 ; vpmaxsq %xmm6,%xmm5,%xmm9 ; vmovdqa %xmm8,%xmm5 ; vmovdqa %xmm9,%xmm6

    // ---- Pass 2 (5 CS) ----
    vpminsq %xmm1,%xmm0,%xmm8 ; vpmaxsq %xmm1,%xmm0,%xmm9 ; vmovdqa %xmm8,%xmm0 ; vmovdqa %xmm9,%xmm1
    vpminsq %xmm2,%xmm1,%xmm8 ; vpmaxsq %xmm2,%xmm1,%xmm9 ; vmovdqa %xmm8,%xmm1 ; vmovdqa %xmm9,%xmm2
    vpminsq %xmm3,%xmm2,%xmm8 ; vpmaxsq %xmm3,%xmm2,%xmm9 ; vmovdqa %xmm8,%xmm2 ; vmovdqa %xmm9,%xmm3
    vpminsq %xmm4,%xmm3,%xmm8 ; vpmaxsq %xmm4,%xmm3,%xmm9 ; vmovdqa %xmm8,%xmm3 ; vmovdqa %xmm9,%xmm4
    vpminsq %xmm5,%xmm4,%xmm8 ; vpmaxsq %xmm5,%xmm4,%xmm9 ; vmovdqa %xmm8,%xmm4 ; vmovdqa %xmm9,%xmm5

    // ---- Pass 3 (4 CS) ----
    vpminsq %xmm1,%xmm0,%xmm8 ; vpmaxsq %xmm1,%xmm0,%xmm9 ; vmovdqa %xmm8,%xmm0 ; vmovdqa %xmm9,%xmm1
    vpminsq %xmm2,%xmm1,%xmm8 ; vpmaxsq %xmm2,%xmm1,%xmm9 ; vmovdqa %xmm8,%xmm1 ; vmovdqa %xmm9,%xmm2
    vpminsq %xmm3,%xmm2,%xmm8 ; vpmaxsq %xmm3,%xmm2,%xmm9 ; vmovdqa %xmm8,%xmm2 ; vmovdqa %xmm9,%xmm3
    vpminsq %xmm4,%xmm3,%xmm8 ; vpmaxsq %xmm4,%xmm3,%xmm9 ; vmovdqa %xmm8,%xmm3 ; vmovdqa %xmm9,%xmm4

    // ---- Pass 4 (3 CS) ----
    vpminsq %xmm1,%xmm0,%xmm8 ; vpmaxsq %xmm1,%xmm0,%xmm9 ; vmovdqa %xmm8,%xmm0 ; vmovdqa %xmm9,%xmm1
    vpminsq %xmm2,%xmm1,%xmm8 ; vpmaxsq %xmm2,%xmm1,%xmm9 ; vmovdqa %xmm8,%xmm1 ; vmovdqa %xmm9,%xmm2
    vpminsq %xmm3,%xmm2,%xmm8 ; vpmaxsq %xmm3,%xmm2,%xmm9 ; vmovdqa %xmm8,%xmm2 ; vmovdqa %xmm9,%xmm3

    // ---- Pass 5 (2 CS) ----
    vpminsq %xmm1,%xmm0,%xmm8 ; vpmaxsq %xmm1,%xmm0,%xmm9 ; vmovdqa %xmm8,%xmm0 ; vmovdqa %xmm9,%xmm1
    vpminsq %xmm2,%xmm1,%xmm8 ; vpmaxsq %xmm2,%xmm1,%xmm9 ; vmovdqa %xmm8,%xmm1 ; vmovdqa %xmm9,%xmm2

    // ---- Pass 6 (1 CS) ----
    vpminsq %xmm1,%xmm0,%xmm8 ; vpmaxsq %xmm1,%xmm0,%xmm9 ; vmovdqa %xmm8,%xmm0 ; vmovdqa %xmm9,%xmm1

    // Store sorted results back.
    vmovq   %xmm0, 0(%rsi)
    vmovq   %xmm1, 8(%rsi)
    vmovq   %xmm2, 16(%rsi)
    vmovq   %xmm3, 24(%rsi)
    vmovq   %xmm4, 32(%rsi)
    vmovq   %xmm5, 40(%rsi)
    vmovq   %xmm6, 48(%rsi)
    vmovq   %xmm7, 56(%rsi)

    addq    $64, %rsi
    cmpq    %rsi, %rcx
    jne     .Lloop

.Lend:
    ret
    .size sort8, .-sort8
