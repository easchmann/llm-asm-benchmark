/* popcount.S - bit population count for arrays of 64-bit words
 *              uses shift-and-mask method in general-purpose registers
 *              System V AMD64 ABI, AT&T syntax, GNU assembler
 */

.text
.globl popcount
.type popcount, @function
popcount:
        /* Arguments:
         *   rdi = n (number of elements, >=1)
         *   rsi = pointer to const unsigned long a[]
         *   rdx = pointer to long counts[]
         */

        /* Load constant masks once */
        movabs $0x5555555555555555, %r8      /* 0101... pattern */
        movabs $0x3333333333333333, %r9      /* 0011... pattern */
        movabs $0x0F0F0F0F0F0F0F0F, %r10     /* 00001111... pattern */
        movabs $0x0101010101010101, %r11     /* multiplier */

.Lloop:
        test %rdi, %rdi
        jz .Lend

        mov (%rsi), %rax                     /* load a[i] */

        /* Step 1: 2-bit counts
         * v = v - ((v >> 1) & 0x5555...)
         */
        mov %rax, %rcx
        shr %rcx
        and %r8, %rcx
        sub %rcx, %rax

        /* Step 2: 4-bit counts
         * v = (v & 0x3333...) + ((v >> 2) & 0x3333...)
         */
        mov %rax, %rcx
        shr $2, %rcx
        and %r9, %rcx
        and %r9, %rax
        add %rcx, %rax

        /* Step 3: 8-bit counts
         * v = (v + (v >> 4)) & 0x0F0F...
         */
        mov %rax, %rcx
        shr $4, %rcx
        add %rcx, %rax
        and %r10, %rax

        /* Step 4: sum bytes into top byte
         * v = (v * 0x0101...) >> 56
         */
        imul %r11, %rax
        shr $56, %rax

        mov %rax, (%rdx)                     /* store counts[i] */

        add $8, %rsi                         /* advance a pointer */
        add $8, %rdx                         /* advance counts pointer */
        dec %rdi
        jmp .Lloop

.Lend:
        ret
.size popcount, .-popcount
