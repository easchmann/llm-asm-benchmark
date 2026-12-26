    .text
    .globl  popcount
    .type   popcount, @function

# void popcount(long n, const unsigned long *a, long *counts)
# SysV entry: n = RDI, a = RSI, counts = RDX
popcount:
    # ---- one-time constant setup (all caller-saved, no callee-saved regs used) ----
    vpxor       %ymm7, %ymm7, %ymm7          # ymm7 = zero for vpsadbw
    vmovdqu     .Lc55(%rip), %ymm4           # per-qword 0x55 broadcast
    vmovdqu     .Lc33(%rip), %ymm5           # per-qword 0x33 broadcast
    vmovdqu     .Lc0F(%rip), %ymm6           # per-qword 0x0F broadcast

    # ---- main vector loop: 4 elements at a time via AVX2 SWAR ----
.Lvector_loop:
    cmp         $4, %rdi
    jb          .Ltail

    vmovdqu     (%rsi), %ymm0                # a[i..i+3]

    # step a: ymm0 = ymm0 - ((ymm0 >> 1) & 0x55)  -> 2-bit fields hold popcount of 2 bits
    vpsrlq      $1, %ymm0, %ymm1
    vpand       %ymm4, %ymm1, %ymm1
    vpsubq      %ymm1, %ymm0, %ymm0

    # step b: ymm0 = (ymm0 + (ymm0 >> 2)) & 0x33  -> nibbles hold popcount of nibbles
    vpsrlq      $2, %ymm0, %ymm1
    vpaddb      %ymm1, %ymm0, %ymm0          # field sums <= 4, no nibble overflow
    vpand       %ymm5, %ymm0, %ymm0

    # step c: ymm0 = (ymm0 + (ymm0 >> 4)) & 0x0F  -> each byte holds its own popcount
    vpsrlq      $4, %ymm0, %ymm1
    vpaddb      %ymm1, %ymm0, %ymm0          # byte sums <= 8, no byte overflow
    vpand       %ymm6, %ymm0, %ymm0

    # step d: horizontal byte-sum per qword -> one qword per element,
    #         exactly [pc(a[i]), pc(a[i+1]), pc(a[i+2]), pc(a[i+3])]
    vpsadbw     %ymm7, %ymm0, %ymm0

    # step e: store all 4 counts
    vmovdqu     %ymm0, (%rdx)

    add         $32, %rsi
    add         $32, %rdx
    sub         $4, %rdi
    jmp         .Lvector_loop

    # ---- scalar tail: 0..3 remaining elements, same SWAR on a GP register ----
.Ltail:
    movabs      $0x5555555555555555, %r8     # M55
    movabs      $0x3333333333333333, %r9     # M33
    movabs      $0x0F0F0F0F0F0F0F0F, %r10    # M0F
    movabs      $0x0101010101010101, %r11    # for the final byte-column sum
    test        %rdi, %rdi
    jz          .Ldone

.Ltail_loop:
    mov         (%rsi), %rax

    # rax = rax - ((rax >> 1) & M55)
    mov         %rax, %rcx
    shr         $1, %rcx
    and         %r8, %rcx
    sub         %rcx, %rax

    # rax = (rax + (rax >> 2)) & M33
    mov         %rax, %rcx
    shr         $2, %rcx
    add         %rcx, %rax
    and         %r9, %rax

    # rax = (rax + (rax >> 4)) & M0F   -> each byte = popcount of that byte
    mov         %rax, %rcx
    shr         $4, %rcx
    add         %rcx, %rax
    and         %r10, %rax

    # tot = (rax * 0x0101...) >> 56    (byte sums <= 8*8 = 64 < 256, no overflow)
    imul        %r11, %rax
    shr         $56, %rax

    mov         %rax, (%rdx)
    add         $8, %rsi
    add         $8, %rdx
    dec         %rdi
    jnz         .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   popcount, .-popcount

    # ---- constants in .rodata: 32 bytes each of 0x55 / 0x33 / 0x0F ----
    .section .rodata
    .align  32
.Lc55:
    .quad   0x5555555555555555
    .quad   0x5555555555555555
    .quad   0x5555555555555555
    .quad   0x5555555555555555
.Lc33:
    .quad   0x3333333333333333
    .quad   0x3333333333333333
    .quad   0x3333333333333333
    .quad   0x3333333333333333
.Lc0F:
    .quad   0x0F0F0F0F0F0F0F0F
    .quad   0x0F0F0F0F0F0F0F0F
    .quad   0x0F0F0F0F0F0F0F0F
    .quad   0x0F0F0F0F0F0F0F0F
