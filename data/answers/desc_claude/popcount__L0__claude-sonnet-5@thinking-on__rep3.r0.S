        .text
        .globl  popcount
        .type   popcount, @function

popcount:
        /* rdi = n, rsi = a, rdx = counts */
        xor     %rcx, %rcx              /* i = 0 */

.Lloop:
        mov     (%rsi,%rcx,8), %rax     /* x = a[i] */

        movabs  $0x5555555555555555, %r8
        mov     %rax, %r9
        shr     $1, %r9
        and     %r8, %r9
        sub     %r9, %rax               /* x = x - ((x>>1) & 0x5555...) */

        movabs  $0x3333333333333333, %r8
        mov     %rax, %r9
        and     %r8, %rax
        shr     $2, %r9
        and     %r8, %r9
        add     %r9, %rax               /* x = (x & 0x3333...) + ((x>>2) & 0x3333...) */

        movabs  $0x0f0f0f0f0f0f0f0f, %r8
        mov     %rax, %r9
        shr     $4, %r9
        add     %r9, %rax
        and     %r8, %rax               /* x = (x + (x>>4)) & 0x0f0f... */

        movabs  $0x0101010101010101, %r8
        imul    %r8, %rax
        shr     $56, %rax               /* x = (x * 0x0101...) >> 56 */

        mov     %rax, (%rdx,%rcx,8)     /* counts[i] = x */

        inc     %rcx
        cmp     %rdi, %rcx
        jl      .Lloop

        ret

        .size   popcount, .-popcount
