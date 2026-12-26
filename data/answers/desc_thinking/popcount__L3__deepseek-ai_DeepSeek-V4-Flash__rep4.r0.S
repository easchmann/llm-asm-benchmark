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
    xor     %ecx, %ecx          # i = 0
.Lscalar:
    cmp     %r8, %rcx
    jge     .Lvector_setup
    mov     (%r10,%rcx,8), %rax
    # Popcount for a single 64-bit value (using a simple algorithm)
    mov     %rax, %rdx
    shr     $32, %rdx
    and     $0xFFFFFFFF, %eax
    mov     %eax, %ecx
    shr     $16, %eax
    and     $0xFFFF, %ecx
    and     $0xFFFF, %eax
    mov     %ecx, %esi
    shr     $8, %ecx
    and     $0xFF, %esi
    and     $0xFF, %ecx
    # count bits in %esi
    # We use a lookup table method:
    # (but to keep it simple, we use a loop)
    xor     %edi, %edi
    mov     $8, %ebx
.Lbitloop_s:
    test    %sil, $1
    jz      1f
    inc     %edi
1:  shr     $1, %esi
    dec     %ebx
    jnz     .Lbitloop_s
    # edi has count of low byte
    # now %ecx has high byte
    mov     $8, %ebx
.Lbitloop_s2:
    test    %cl, $1
    jz      2f
    inc     %edi
2:  shr     $1, %cl
    dec     %ebx
    jnz     .Lbitloop_s2
    # Now edi has count for low 16 bits
    # add counts for upper 16 bits (%eax)
    mov     %eax, %esi
    mov     $16, %ebx
.Lbitloop_s3:
    test    %sil, $1
    jz      3f
    inc     %edi
3:  shr     $1, %esi
    dec     %ebx
    jnz     .Lbitloop_s3
    # Now handle upper 32 bits (%rdx)
    mov     %edx, %esi
    mov     $32, %ebx
.Lbitloop_s4:
    test    %sil, $1
    jz      4f
    inc     %edi
4:  shr     $1, %esi
    dec     %ebx
    jnz     .Lbitloop_s4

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
    # Method: use vpsadbw trick or simpler: unpack and use horizontal add
    # We'll use a well-known algorithm:
    #   x = x - ((x >> 1) & 0x5555555555555555)
    #   x = (x & 0x3333333333333333) + ((x >> 2) & 0x3333333333333333)
    #   x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f
    #   x = (x * 0x0101010101010101) >> 56
    # For 4 lanes, we can use vpand, vpsrlq, vpaddq, etc.

    # Load constants (can be precomputed but we'll put them in registers)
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
