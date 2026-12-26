    .text
    .globl popcount
    .type popcount, @function

popcount:
    # System V: rdi = n, rsi = a, rdx = counts
    test    %rdi, %rdi
    jle     .Ldone               # if n <= 0, return

    mov     %rdi, %r8            # r8 = n (total count, used later)
    mov     %rdi, %r9            # r9 = n
    shr     $2, %r9              # r9 = n/4  (number of 4-element groups)

    xor     %eax, %eax           # index = 0

    # AVX2 loop: 4 elements per iteration
.Lloop4:
    test    %r9, %r9
    jz      .Lremainder          # if no more groups, handle tail

    vmovdqu (%rsi, %rax, 8), %ymm0   # load 4 unsigned longs

    # popcount per 64-bit lane using SWAR steps
    vpsrlq  $1, %ymm0, %ymm1
    vpand   CONST_5555(%rip), %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0

    vpsrlq  $2, %ymm0, %ymm1
    vpand   CONST_3333(%rip), %ymm1, %ymm1
    vpand   CONST_3333(%rip), %ymm0, %ymm0
    vpaddq  %ymm1, %ymm0, %ymm0

    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   CONST_0F0F(%rip), %ymm0, %ymm0

    vpsrlq  $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpsrlq  $16, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpsrlq  $32, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   CONST_3F(%rip), %ymm0, %ymm0   # each lane: 0..64

    vmovdqu %ymm0, (%rdx, %rax, 8)

    add     $4, %eax
    dec     %r9
    jmp     .Lloop4

.Lremainder:
    # Calculate remainder start index: (n/4)*4
    mov     %edi, %r8d
    and     $3, %r8d             # remainder = n % 4
    jz      .Ldone               # if remainder 0, done

    # eax already points to the start of the last group of 4
    # We need to use eax as the index for the remainder

.Lloop1:
    test    %r8d, %r8d
    jz      .Ldone

    mov     (%rsi, %rax, 8), %rcx

    # scalar popcount for rcx (64-bit)
    mov     %rcx, %r9
    shr     $1, %r9
    movabs  $0x5555555555555555, %r10
    and     %r10, %r9
    sub     %r9, %rcx

    mov     %rcx, %r9
    shr     $2, %r9
    movabs  $0x3333333333333333, %r10
    and     %r10, %r9
    and     %r10, %rcx
    add     %r9, %rcx

    mov     %rcx, %r9
    shr     $4, %r9
    add     %r9, %rcx
    movabs  $0x0F0F0F0F0F0F0F0F, %r10
    and     %r10, %rcx

    mov     %rcx, %r9
    shr     $8, %r9
    and     %r10, %r9
    add     %r9, %rcx
    mov     %rcx, %r9
    shr     $16, %r9
    add     %r9, %rcx
    mov     %rcx, %r9
    shr     $32, %r9
    add     %r9, %rcx
    and     $0xFF, %ecx

    mov     %rcx, (%rdx, %rax, 8)

    inc     %eax
    dec     %r8d
    jmp     .Lloop1

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 32
CONST_5555:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
CONST_3333:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
CONST_0F0F:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
CONST_3F:
    .quad 0x3F
    .quad 0x3F
    .quad 0x3F
    .quad 0x3F

.size popcount, .Ldone-popcount
