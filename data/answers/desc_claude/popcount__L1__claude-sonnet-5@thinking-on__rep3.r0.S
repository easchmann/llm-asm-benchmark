        .text
        .globl popcount
        .type popcount,@function

popcount:
        # void popcount(long n, const unsigned long *a, long *counts)
        # rdi = n, rsi = a, rdx = counts
        push    %rbx

        movabs  $0x5555555555555555, %r8
        movabs  $0x3333333333333333, %r9
        movabs  $0x0f0f0f0f0f0f0f0f, %r10
        movabs  $0x0101010101010101, %r11

        xor     %rcx, %rcx          # i = 0

.Lloop:
        cmp     %rdi, %rcx
        jge     .Ldone

        mov     (%rsi,%rcx,8), %rax   # x = a[i]

        mov     %rax, %rbx
        shr     $1, %rbx
        and     %r8, %rbx
        sub     %rbx, %rax            # x -= (x>>1) & 0x5555...

        mov     %rax, %rbx
        shr     $2, %rbx
        and     %r9, %rbx
        and     %r9, %rax
        add     %rbx, %rax            # x = (x & 0x3333...) + ((x>>2) & 0x3333...)

        mov     %rax, %rbx
        shr     $4, %rbx
        add     %rbx, %rax
        and     %r10, %rax            # x = (x + (x>>4)) & 0x0f0f...

        imul    %r11, %rax            # x *= 0x0101...0101
        shr     $56, %rax             # result in low byte, shifted to bottom

        mov     %rax, (%rdx,%rcx,8)   # counts[i] = popcount

        inc     %rcx
        jmp     .Lloop

.Ldone:
        pop     %rbx
        ret

        .size popcount, .-popcount
