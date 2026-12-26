# void popcount(long n, const unsigned long *a, long *counts)
# System V AMD64: rdi = n, rsi = a, rdx = counts
# AT&T syntax, GNU as.

        .section .rodata
        .p2align 3
.Lm1:   .quad 0x5555555555555555
.Lm2:   .quad 0x3333333333333333
.Lm4:   .quad 0x0f0f0f0f0f0f0f0f

        .text
        .globl  popcount
        .type   popcount, @function
popcount:
        # ---- vector setup (AVX2) ----
        vpbroadcastq .Lm1(%rip), %ymm8      # 0x5555... in each qword
        vpbroadcastq .Lm2(%rip), %ymm9      # 0x3333...
        vpbroadcastq .Lm4(%rip), %ymm10     # 0x0f0f...
        vpxor        %ymm11, %ymm11, %ymm11 # zero (for vpsadbw)

        # ---- scalar constants ----
        movabs $0x5555555555555555, %r10
        movabs $0x3333333333333333, %r11
        movabs $0x0f0f0f0f0f0f0f0f, %r12
        movabs $0x0101010101010101, %r13

        xor     %ecx, %ecx                  # i = 0
        mov     %rdi, %r8
        and     $-4, %r8                    # r8 = n rounded down to multiple of 4

        # ---- vector loop: 4 elements per iteration ----
.Lvec:
        cmp     %r8, %rcx
        jge     .Lvec_done

        vmovdqu (%rsi,%rcx,8), %ymm0        # load 4 x u64

        # x = x - ((x >> 1) & 0x55..)
        vpsrlq  $1, %ymm0, %ymm1
        vpand   %ymm8, %ymm1, %ymm1
        vpsubq  %ymm1, %ymm0, %ymm0

        # x = (x & 0x33..) + ((x >> 2) & 0x33..)
        vpsrlq  $2, %ymm0, %ymm1
        vpand   %ymm9, %ymm0, %ymm0
        vpand   %ymm9, %ymm1, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0

        # x = (x + (x >> 4)) & 0x0f..   -> per-byte counts
        vpsrlq  $4, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0
        vpand   %ymm10, %ymm0, %ymm0

        # sum the 8 bytes of each qword into the low 16 bits
        vpsadbw %ymm11, %ymm0, %ymm0

        vmovdqu %ymm0, (%rdx,%rcx,8)        # store 4 x long

        add     $4, %rcx
        jmp     .Lvec

.Lvec_done:
        vzeroupper

        # ---- scalar tail: remaining 0..3 elements ----
.Ltail:
        cmp     %rdi, %rcx
        jge     .Ldone

        mov     (%rsi,%rcx,8), %rax

        mov     %rax, %r9
        shr     $1, %r9
        and     %r10, %r9
        sub     %r9, %rax                   # x -= (x>>1) & 0x55..

        mov     %rax, %r9
        and     %r11, %rax
        shr     $2, %r9
        and     %r11, %r9
        add     %r9, %rax                   # x = (x&0x33) + ((x>>2)&0x33)

        mov     %rax, %r9
        shr     $4, %r9
        add     %r9, %rax
        and     %r12, %rax                  # per-byte counts

        imul    %r13, %rax                  # sum bytes into top byte
        shr     $56, %rax

        mov     %rax, (%rdx,%rcx,8)

        inc     %rcx
        jmp     .Ltail

.Ldone:
        ret
        .size   popcount, .-popcount

        .section .note.GNU-stack,"",@progbits
