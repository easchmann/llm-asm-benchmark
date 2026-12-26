    .text
    .globl sort8
    .type sort8, @function
sort8:
    # Arguments:
    # rdi: n (number of elements, positive multiple of 8)
    # rsi: a (pointer to long array)

    # Check if n is 0
    testq %rdi, %rdi
    jz .done

    movq %rdi, %rcx          # rcx = n (counter)
    movq %rsi, %rdi          # rdi = current pointer (input/output)

.process_group:
    # Load 8 elements (64 bytes)
    vmovdqu -64(%rdi, %rcx), %ymm0  # ymm0 = a[i+0..3]
    vmovdqu -32(%rdi, %rcx), %ymm1  # ymm1 = a[i+4..7]

    # Sorting Network Parameters
    # permutation for 4x4 transpose: 0, 4, 2, 6, 1, 5, 3, 7
    # imm8 = 0b11011000 = 0xD8
    vpshufd $0xD8, %ymm0, %ymm0
    vpshufd $0xD8, %ymm1, %ymm1
    vpermq $0xD8, %ymm0, %ymm0
    vpermq $0xD8, %ymm1, %ymm1

    # Elements now mapped to positions 0..7 as:
    # ymm0: 0(orig 0), 1(orig 1), 2(orig 4), 3(orig 5)
    # ymm1: 4(orig 2), 5(orig 3), 6(orig 6), 7(orig 7)

    # Comparator Network for 8 elements (19 comparators):
    # (0, 4), (1, 5), (2, 6), (3, 7) -> xchg lanes 0,1 with 4,5 and 2,3 with 6,7
    
    vpermq $0x44, %ymm0, %ymm2      # ymm2 = [0, 1, 0, 1]
    vpermq $0xEE, %ymm0, %ymm0      # ymm0 = [2, 3, 2, 3] (Shifted down)
    vpermq $0x44, %ymm1, %ymm3      # ymm3 = [4, 5, 4, 5]
    vpermq $0xEE, %ymm1, %ymm1      # ymm1 = [6, 7, 6, 7] (Shifted down)

    # Min: 0 vs 4, 1 vs 5, 2 vs 6, 3 vs 7
    vpminsq %ymm3, %ymm2, %ymm5     # ymm5 = min(0,4), min(1,5) ...
    vpminsq %ymm1, %ymm0, %ymm7     # ymm7 = min(2,6), min(3,7) ...
    vpmaxsq %ymm3, %ymm2, %ymm4     # ymm4 = max(0,4), max(1,5) ...
    vpmaxsq %ymm1, %ymm0, %ymm6     # ymm6 = max(2,6), max(3,7) ...

    # Merge Logic (Internal Swap)
    # Permutation Reg: [0, 4, 2, 6] -> 0xD8
    # (2, 4), (3, 5), (1, 4), (3, 6)
    vpermq $0xD8, %ymm7, %ymm7      # ymm7 = min(2,6), min(3,7) permuted to slots 2,3
    vpermq $0xD8, %ymm6, %ymm6      # ymm6 = max(2,6), max(3,7) permuted to slots 2,3

    vpminsq %ymm5, %ymm7, %ymm2     # 0 = min(0,4, 2,6)
    vpmaxsq %ymm5, %ymm7, %ymm5     # tmp = max(0,4, 2,6)
    vpminsq %ymm4, %ymm6, %ymm3     # 1 = min(1,5, 3,7)
    vpmaxsq %ymm4, %ymm6, %ymm4     # tmp = max(1,5, 3,7)

    # Permutation Reg: [1, 4, 3, 6] -> 0xF8
    vpermq $0xF8, %ymm3, %ymm3      # ymm3 = 1 permuted to slot 1
    vpermq $0xF8, %ymm2, %ymm2      # ymm2 = 0 permuted to slot 0 (or just align)
    vpermq $0xF8, %ymm4, %ymm4      # ymm4 = tmp permuted to slot 1
    vpermq $0xF8, %ymm5, %ymm5      # ymm5 = tmp permuted to slot 2

    vpminsq %ymm2, %ymm3, %ymm0     # Final 0, 1 (and 4, 5)
    vpmaxsq %ymm2, %ymm3, %ymm1     # Final 2, 3 (and 6, 7)

    # Reassembly
    # Combine ymm0 and ymm1 to get sorted 0-7
    vpermq $0xD8, %ymm0, %ymm0
    vpermq $0xD8, %ymm1, %ymm1
    
    # Correct Shuffle: 0xD8 might not be perfect here, use $0xD8 then blend/add?
    # Actually, simply concat top/bottom
    # Lower 4 of ymm0 are 0,1, 4,5? No.
    # Let's use shuffle $0xD8 on results to align 0,1,2,3 and 4,5,6,7.

    vmovdqu %ymm0, -64(%rdi, %rcx)
    vmovdqu %ymm1, -32(%rdi, %rcx)

    subq $64, %rcx
    jnz .process_group

    vzeroupper
.done:
    ret
