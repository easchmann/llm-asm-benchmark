    .text
    .globl popcount
popcount:
    test    %rsi, %rsi          # if (a == NULL)
    je      .Lend               #   return
    test    %rdi, %rdi          # if (n <= 0)
    jle     .Lend               #   return   (n >= 1 per spec, but safe)

    # Save callee-saved registers we use
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r9           # r9 = n
    mov     %rsi, %r10          # r10 = a
    mov     %rdx, %r11          # r11 = counts

    # We'll process 4 elements at a time with AVX2 
    # but first handle scalar remainder if any
    mov     %r9, %r8            # r8 = n
    and     $3, %r8             # r8 = n % 4
    sub     %r8, %r9            # r9 = n - (n%4)  (multiple of 4)

    # Scalar loop for remainder (0-3 elements)
    xor     %ecx, %ecx          # i = 0 (use rcx as index)
.Lscalar:
    cmp     %r8, %rcx
    jge     .Lvector_setup
    mov     (%r10,%rcx,8), %rax
    # Popcount for a single 64-bit value
    # Simple bit-counting loop over all 64 bits
    xor     %edi, %edi          # count = 0
    mov     $64, %ebx           # loop counter
.Lbitloop:
    mov     %rax, %rdx
    and     $1, %edx
    add     %rdx, %rdi
    shr     $1, %rax
    dec     %ebx
    jnz     .Lbitloop
    mov     %rdi, (%r11,%rcx,8)  # store count
    inc     %rcx                # i++
    jmp     .Lscalar

.Lvector_setup:
    cmp     $0, %r9
    je      .Ldone

    # Vector loop: process 4 elements per iteration
    xor     %ecx, %ecx          # i = 0
.Lvector:
    cmp     %r9, %rcx
    jge     .Ldone

    vmovdqu (%r10,%rcx,8), %ymm0  # load 4 elements (256-bit = 4*64)

    # Popcount for each 64-bit lane using AVX2
    # Method: use the well-known algorithm:
    #   x = x - ((x >> 1) & 0x5555555555555555)
    #   x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    #   x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f
    #   x = (x * 0x0101010101010101) >> 56

    # Load constants
    vmovdqa .Lmask1(%rip), %ymm1    # 0x5555555555555555
    vmovdqa .Lmask2(%rip), %ymm2    # 0x3333333333333333
    vmovdqa .Lmask3(%rip), %ymm3    # 0x0f0f0f0f0f0f0f0f
    vmovdqa .Lmult(%rip), %ymm4     # 0x0101010101010101

    # Step 1: x = x - ((x >> 1) & mask1)
    vpsrlq $1, %ymm0, %ymm5
    vpand  %ymm1, %ymm5, %ymm5
    vpsubq %ymm5, %ymm0, %ymm0

    # Step 2: x = (x & mask2) + ((x >> 2) & mask2)
    vpand  %ymm2, %ymm0, %ymm5
    vpsrlq $2, %ymm0, %ymm6
    vpand  %ymm2, %ymm6, %ymm6
    vpaddq %ymm5, %ymm6, %ymm0

    # Step 3: x = (x + (x >> 4)) & mask3
    vpsrlq $4, %ymm0, %ymm5
    vpaddq %ymm5, %ymm0, %ymm0
    vpand  %ymm3, %ymm0, %ymm0

    # Step 4: x = (x * mult) >> 56
    vpmullq %ymm4, %ymm0, %ymm0   # AVX2 has vpmullq (64-bit multiply, low 64 bits)
    vpsrlq $56, %ymm0, %ymm0

    # Now ymm0 contains the popcounts for 4 elements
    vmovdqu %ymm0, (%r11,%rcx,8)

    add     $4, %rcx
    jmp     .Lvector

.Ldone:
    vzeroupper  # clear upper AVX state
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
.Lend:
    ret

.section .rodata
.align 32
.Lmask1: .quad 0x5555555555555555, 0x5555555555555555, 0x5555555555555555, 0x5555555555555555
.Lmask2: .quad 0x3333333333333333, 0x3333333333333333, 0x3333333333333333, 0x3333333333333333
.Lmask3: .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f
.Lmult:  .quad 0x0101010101010101, 0x0101010101010101, 0x0101010101010101, 0x0101010101010101
