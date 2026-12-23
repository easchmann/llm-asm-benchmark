    .text
    .globl sort8
sort8:
    # sort8(long n, long *a)
    # rdi = n, rsi = a

    # We process 8 longs (64 bytes) at a time using ymm registers.
    # NET pairs are constants, expanded directly in code.

    xorl    %eax, %eax              # offset = 0 (byte offset into array)

.Lloop:
    cmpq    %rax, %rdi              # if (offset >= n*8) done
    jbe     .Ldone

    # load 8 longs (64 bytes) into ymm0..ymm3 for the current block
    vmovdqu (%rsi, %rax), %ymm0     # v[0..7] in lanes 0..7
    # We will load all 8 longs into registers, but we can do pairwise using extraction.

    # We'll implement the 19 comparators using vpermd and vpminq/vpmaxq patterns.
    # Since NET is fixed, we can unroll and do 19 compare-exchange steps.
    # Technique: extract two offsets, compare, blend.

    # For each comparator (i,j):
    #   lo = v[i], hi = v[j], if (lo > hi) swap.

    # We'll do it by extracting to regular registers. For speed, could do SSE but AVX2 allows 256-bit ops.
    # For clarity, we'll do scalar for each comparator, but can vectorize.

    # --- Comparator 0: (0,1)
    movq    (%rsi, %rax), %rcx      # v[0]
    movq    8(%rsi, %rax), %rdx     # v[1]
    cmpq    %rdx, %rcx
    jle     .Lc1
    movq    %rdx, (%rsi, %rax)
    movq    %rcx, 8(%rsi, %rax)
.Lc1:
    # --- Comparator 1: (2,3)
    movq    16(%rsi, %rax), %rcx
    movq    24(%rsi, %rax), %rdx
    cmpq    %rdx, %rcx
    jle     .Lc2
    movq    %rdx, 16(%rsi, %rax)
    movq    %rcx, 24(%rsi, %rax)
.Lc2:
    # --- Comparator 2: (4,5)
    movq    32(%rsi, %rax), %rcx
    movq    40(%rsi, %rax), %rdx
    cmpq    %rdx, %rcx
    jle     .Lc3
    movq    %rdx, 32(%rsi, %rax)
    movq    %rcx, 40(%rsi, %rax)
.Lc3:
    # --- Comparator 3: (6,7)
    movq    48(%rsi, %rax), %rcx
    movq    56(%rsi, %rax), %rdx
    cmpq    %rdx, %rcx
    jle     .Lc4
    movq    %rdx, 48(%rsi, %rax)
    movq    %rcx, 56(%rsi, %rax)
.Lc4:
    # --- Comparator 4: (0,2)
    movq    (%rsi, %rax), %rcx
    movq    16(%rsi, %rax), %rdx
    cmpq    %rdx, %rcx
    jle     .Lc5
    movq    %rdx, (%rsi, %rax)
    movq    %rcx, 16(%rsi, %rax)
.Lc5:
    # --- Comparator 5: (1,3)
    movq    8(%rsi, %rax), %rcx
    movq    24(%rsi, %rax), %rdx
    cmpq    %rdx, %rcx
    jle     .Lc6
    movq    %rdx, 8(%rsi, %rax)
    movq    %rcx, 24(%rsi, %rax)
.Lc6:
    # --- Comparator 6: (4,6)
    movq    32(%rsi, %rax), %rcx
    movq    48(%rsi, %rax), %rdx
    cmpq    %rdx, %rcx
    jle     .Lc7
    movq    %rdx, 32(%rsi, %rax)
    movq    %rcx, 48(%rsi, %rax)
.Lc7:
    # --- Comparator 7: (5,7)
    movq    40(%rsi, %rax), %rcx
    movq    56(%rsi, %rax), %rdx
    cmpq    %rdx, %rcx
    jle     .Lc8
    movq    %rdx, 40(%rsi, %rax)
    movq    %rcx, 56(%rsi, %rax)
.Lc8:
    # --- Comparator 8: (1,2)
    movq    8(%rsi, %rax), %rcx
    movq    16(%rsi, %rax), %rdx
    cmpq    %rdx, %rcx
    jle     .Lc9
    movq    %rdx, 8(%rsi, %rax)
    movq    %rcx, 16(%rsi, %rax)
.Lc9:
    # --- Comparator 9: (5,6)
    movq    40(%rsi, %rax), %rcx
    movq    48(%rsi, %rax), %rdx
    cmpq    %rdx, %rcx
    jle     .Lc10
    movq    %rdx, 40(%rsi, %rax)
    movq    %rcx, 48(%rsi, %rax)
.Lc10:
    # --- Comparator 10: (0,4)
    movq    (%rsi, %rax), %rcx
    movq    32(%rsi, %rax), %rdx
    cmpq    %rdx, %rcx
    jle     .Lc11
    movq    %rdx, (%rsi, %rax)
    movq    %rcx, 32(%rsi, %rax)
.Lc11:
    # --- Comparator 11: (3,7)
    movq    24(%rsi, %rax), %rcx
    movq    56(%rsi, %rax), %rdx
    cmpq    %rdx, %rcx
    jle     .Lc12
    movq    %rdx, 24(%rsi, %rax)
    movq    %rcx, 56(%rsi, %rax)
.Lc12:
    # --- Comparator 12: (1,5)
    movq    8(%rsi, %rax), %rcx
    movq    40(%rsi, %rax), %rdx
    cmpq    %rdx, %rcx
    jle     .Lc13
    movq    %rdx, 8(%rsi, %rax)
    movq    %rcx, 40(%rsi, %rax)
.Lc13:
    # --- Comparator 13: (2,6)
    movq    16(%rsi, %rax), %rcx
    movq    48(%rsi, %rax), %rdx
    cmpq    %rdx, %rcx
    jle     .Lc14
    movq    %rdx, 16(%rsi, %rax)
    movq    %rcx, 48(%rsi, %rax)
.Lc14:
    # --- Comparator 14: (1,4)
    movq    8(%rsi, %rax), %rcx
    movq    32(%rsi, %rax), %rdx
    cmpq    %rdx, %rcx
    jle     .Lc15
    movq    %rdx, 8(%rsi, %rax)
    movq    %rcx, 32(%rsi, %rax)
.Lc15:
    # --- Comparator 15: (3,6)
    movq    24(%rsi, %rax), %rcx
    movq    48(%rsi, %rax), %rdx
    cmpq    %rdx, %rcx
    jle     .Lc16
    movq    %rdx, 24(%rsi, %rax)
    movq    %rcx, 48(%rsi, %rax)
.Lc16:
    # --- Comparator 16: (2,4)
    movq    16(%rsi, %rax), %rcx
    movq    32(%rsi, %rax), %rdx
    cmpq    %rdx, %rcx
    jle     .Lc17
    movq    %rdx, 16(%rsi, %rax)
    movq    %rcx, 32(%rsi, %rax)
.Lc17:
    # --- Comparator 17: (3,5)
    movq    24(%rsi, %rax), %rcx
    movq    40(%rsi, %rax), %rdx
    cmpq    %rdx, %rcx
    jle     .Lc18
    movq    %rdx, 24(%rsi, %rax)
    movq    %rcx, 40(%rsi, %rax)
.Lc18:
    # --- Comparator 18: (3,4)
    movq    24(%rsi, %rax), %rcx
    movq    32(%rsi, %rax), %rdx
    cmpq    %rdx, %rcx
    jle     .Lc19
    movq    %rdx, 24(%rsi, %rax)
    movq    %rcx, 32(%rsi, %rax)
.Lc19:

    # advance to next block
    addq    $64, %rax               # 8 longs * 8 bytes = 64 bytes
    jmp     .Lloop

.Ldone:
    vzeroupper
    ret
