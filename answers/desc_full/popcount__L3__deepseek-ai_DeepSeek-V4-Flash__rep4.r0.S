    .text
    .globl popcount
    .type popcount, @function

popcount:
    # System V: rdi = n, rsi = a, rdx = counts
    test    %rdi, %rdi
    jle     .Ldone              # if n <= 0, exit

    # Handle scalar remainder first (we'll process 4 at a time now)
    mov     %rdi, %r8           # r8 = n (save for later)
    shr     $2, %r8             # r8 = n/4 (number of 4-element groups)
    
    # Process 4 elements at a time using AVX2
    xor     %eax, %eax          # j = 0 (index)
.Lloop4:
    test    %r8, %r8
    jz      .Lremainder         # if no more groups, go to remainder
    
    vmovdqu (%rsi, %rax, 8), %ymm0   # load 4 unsigned longs
    vpandn %ymm0, %ymm0, %ymm1       # zero (not needed, we'll use pshufb)
    
    # Use the classic popcount trick with 4-bit nibbles
    # Do not use vpopcntdq (AVX-512), so use manual popcount
    
    vpsrlq  $1, %ymm0, %ymm1    # ymm1 = a >> 1
    vpand   CONST_0x5555..., %ymm1, %ymm1  # mask bits
    vpsubq  %ymm1, %ymm0, %ymm0  # ymm0 = a - (a>>1 & mask)
    
    vpsrlq  $2, %ymm0, %ymm1    # ymm1 = a_2 >> 2
    vpand   CONST_0x3333..., %ymm1, %ymm1
    vpand   CONST_0x3333..., %ymm0, %ymm0
    vpaddq  %ymm1, %ymm0, %ymm0  # ymm0 = (a_2 & mask) + ((a_2>>2)&mask)
    
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0  # ymm0 = x + (x>>4)
    
    vpand   CONST_0x0F0F..., %ymm0, %ymm0  # mask to 4-bit groups
    
    # Now multiply by 0x010101... to sum nibbles
    vpmullq CONST_0x0101010101010101, %ymm0, %ymm0  # needs AVX2? Actually vpmullq is AVX-512, so use a different method
    
    # Use the standard multiply approach (shift + add)
    vpsrlq  $8, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpsrlq  $16, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpsrlq  $32, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   CONST_0x3F, %ymm0, %ymm0   # final mask to 6 bits (max 64)
    
    vmovdqu %ymm0, (%rdx, %rax, 8)     # store 4 counts
    
    add     $4, %eax
    dec     %r8
    jmp     .Lloop4

.Lremainder:
    # Handle remaining 0-3 elements
    mov     %edi, %r8d          # n
    and     $3, %r8d            # remainder = n % 4
    xor     %eax, %eax          # index = 0
.Lloop1:
    test    %r8d, %r8d
    jz      .Ldone
    mov     (%rsi, %rax, 8), %rcx
    # scalar popcount for rcx
    mov     %rcx, %r9
    shr     $1, %r9
    and     $0x5555555555555555, %r9
    sub     %r9, %rcx
    
    mov     %rcx, %r9
    shr     $2, %r9
    and     $0x3333333333333333, %r9
    and     $0x3333333333333333, %rcx
    add     %r9, %rcx
    
    mov     %rcx, %r9
    shr     $4, %r9
    add     %r9, %rcx
    mov     %rcx, %r9
    and     $0x0F0F0F0F0F0F0F0F, %r9
    shr     $8, %rcx
    and     $0x0F0F0F0F0F0F0F0F, %rcx
    add     %r9, %rcx
    
    # Now multiply by 0x010101...
    mov     %rcx, %r9
    shr     $16, %r9
    add     %r9, %rcx
    mov     %rcx, %r9
    shr     $32, %r9
    add     %r9, %rcx
    and     $0xFF, %rcx
    
    mov     %rcx, (%rdx, %rax, 8)
    inc     %eax
    dec     %r8d
    jmp     .Lloop1

.Ldone:
    ret

    .section .rodata
    .align 32
CONST_0x5555...:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
CONST_0x3333...:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
CONST_0x0F0F...:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
CONST_0x3F:
    .quad 0x3F
    .quad 0x3F
    .quad 0x3F
    .quad 0x3F
    .quad 0x0101010101010101
    .quad 0x0101010101010101
    .quad 0x0101010101010101
    .quad 0x0101010101010101

.size popcount, .-popcount
