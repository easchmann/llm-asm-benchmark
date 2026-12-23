.globl sort8

.text
# void sort8(long n, long *a)
# System V calling convention: n is in %rdi, a is in %rsi
sort8:
    testq %rdi, %rdi
    jle .done_main
    
    xorq %r11, %r11      # i = 0

.loop_outer:
    cmpq %rdi, %r11
    jge .done_main

    # Load a[i]..a[i+7] into ymm0
    vmovdqu (%rsi, %r11, 8), %ymm0

    # Sort
    # 1. Odd/Even sort (transposed)
    vpermilpd $0x00, %ymm0, %ymm1
    vpermilpd $0x0F, %ymm0, %ymm2
    vpminsd %ymm1, %ymm2, %ymm3
    vpmaxsd %ymm1, %ymm2, %ymm4
    vpblendd $0xAA, %ymm4, %ymm3, %ymm0
    
    # 2. Intra-lane sort distance 2
    vpermilpd $0, %ymm0, %ymm1
    vpermilpd $15, %ymm0, %ymm2
    vpminsd %ymm1, %ymm2, %ymm3
    vpmaxsd %ymm1, %ymm2, %ymm4
    vpblendd $0xCC, %ymm4, %ymm3, %ymm0

    # 3. Cross-lane merge
    vperm2i128 $0x20, %ymm0, %ymm0, %ymm1
    vpminsd %ymm1, %ymm0, %ymm2
    vpmaxsd %ymm1, %ymm0, %ymm3
    vpblendd $0xF0, %ymm3, %ymm2, %ymm0

    # 4. Intra-lane sort distance 2
    vpermilpd $0, %ymm0, %ymm1
    vpermilpd $15, %ymm0, %ymm2
    vpminsd %ymm1, %ymm2, %ymm3
    vpmaxsd %ymm1, %ymm2, %ymm4
    vpblendd $0xCC, %ymm4, %ymm3, %ymm0

    # 5. Odd/Even sort distance 1
    vpermilpd $0x00, %ymm0, %ymm1
    vpermilpd $0x0F, %ymm0, %ymm2
    vpminsd %ymm1, %ymm2, %ymm3
    vpmaxsd %ymm1, %ymm2, %ymm4
    vpblendd $0xAA, %ymm4, %ymm3, %ymm0

    vmovdqu %ymm0, (%rsi, %r11, 8)

    addq $8, %r11
    jmp .loop_outer

.done_main:
    vzeroupper
    ret
