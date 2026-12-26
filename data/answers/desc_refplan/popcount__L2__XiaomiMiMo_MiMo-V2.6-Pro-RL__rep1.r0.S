        .text
        .globl  popcount
        .type   popcount, @function
popcount:
        /* rdi = n, rsi = a, rdx = counts  (System V) */

        movabsq $0x5555555555555555, %r8    /* mask for 2-bit fields  */
        movabsq $0x3333333333333333, %r9    /* mask for 4-bit fields  */
        movabsq $0x0F0F0F0F0F0F0F0F, %r10   /* mask for 8-bit fields  */
        movabsq $0x0101010101010101, %r11   /* horizontal sum         */

        testq   %rdi, %rdi
        jle     .Ldone                      /* n >= 1 is guaranteed */

        .align  16
.Lloop:
        movq    (%rsi), %rax                /* v = a[i]               */

        movq    %rax, %rcx
        shrq    $1, %rcx                    /* logical shift          */
        andq    %r8, %rcx
        subq    %rcx, %rax                  /* counts in 2-bit fields */

        movq    %rax, %rcx
        andq    %r9, %rcx
        shrq    $2, %rax
        andq    %r9, %rax
        addq    %rcx, %rax                  /* counts in 4-bit fields */

        movq    %rax, %rcx
        shrq    $4, %rcx
        addq    %rcx, %rax
        andq    %r10, %rax                  /* counts in each byte     */

        imulq   %r11, %rax                  /* keep low 64 bits        */
        shrq    $56, %rax                   /* total: bits 56..63      */

        movq    %rax, (%rdx)

        addq    $8, %rsi
        addq    $8, %rdx
        decq    %rdi
        jne     .Lloop

.Ldone:
        ret
        .size   popcount, .-popcount

        .section .note.GNU-stack,"",@progbits
