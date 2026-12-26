    .text
    .globl popcount
popcount:
    # rdi = n, rsi = a, rdx = counts
    test    %rdi, %rdi
    jle     .Lend
    test    %rsi, %rsi
    je      .Lend

    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r9           # r9 = n
    mov     %rsi, %r10          # r10 = a
    mov     %rdx, %r11          # r11 = counts

    # Process scalar remainder (n % 4)
    mov     %r9, %r8
    and     $3, %r8              # r8 = n % 4
    sub     %r8, %r9            # r9 = n - (n%4) = multiple of 4

    xor     %ecx, %ecx
.Lscalar:
    cmp     %r8, %rcx
    jge     .Lvector_setup
    mov     (%r10,%rcx,8), %rax
    # popcount for 64-bit value using simple loop
    xor     %edi, %edi
    mov     $64, %ebx
.Lbitloop:
    mov     %rax, %rdx
    and     $1, %edx
    add     %rdx, %rdi
    shr     $1, %rax
    dec     %ebx
    jnz     .Lbitloop
    mov     %rdi, (%r11,%rcx,8)
    inc     %rcx
    jmp     .Lscalar

.Lvector_setup:
    cmp     $0, %r9
    je      .Ldone

    # Load constants for AVX2 popcount
    vmovdqa .Lmask1(%rip), %ymm1    # 0x5555555555555555
    vmovdqa .Lmask2(%rip), %ymm2    # 0x3333333333333333
    vmovdqa .Lmask3(%rip), %ymm3    # 0x0f0f0f0f0f0f0f0f
    vmovdqa .Llowmask(%rip), %ymm4  # 0x0101010101010101

    xor     %ecx, %ecx
.Lvector:
    cmp     %r9, %rcx
    jge     .Ldone

    vmovdqu (%r10,%rcx,8), %ymm0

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

    # Step 4: multiply by 0x0101010101010101 and shift right 56
    # Use vpmullq? No – that requires AVX-512. Instead:
    # We can use vpmaddubsw: With bytes, each byte holds 0-16,
    # multiply by 1 and add adjacent bytes to get 16-bit sums.
    # Better use integer multiply via unpacking, but simpler:
    # Use vpsadbw to sum bytes within each 64-bit lane after
    # setting each byte to its popcount using a lookup table.
    
    # For pure AVX2, use the standard trick:
    # First split each 64-bit into 8 bytes, popcount each byte,
    # then sum the bytes vertically.
    
    # Let's use the classic Hazelnut method:
    vmovdqa .Llowmask(%rip), %ymm4
    
    # Here's a correct AVX2 popcount for 64-bit lanes:
    # Use _mm256_sad_epu8 with a zero vector after computing 
    # byte popcounts using vpshufb.
    
    # Simpler: use vpand, vpsrlq, vpaddq repeatedly on 4-bit groups.
    # After step 3, each byte holds count of set bits in that byte (0-8).
    # Now we sum all 8 bytes in each 64-bit lane:
    vpxor  %ymm5, %ymm5, %ymm5
    vpsadbw %ymm5, %ymm0, %ymm0  # Sum bytes within each 64-bit lane => 16 bits per lane
    
    # Now ymm0 has counts (16-bit) for each of 4 lanes, but we need 64-bit store.
    # Convert to 64-bit by just storing, but counts fit in 16 bits.
    # The result is 16-bit per lane; we need 64-bit per lane.
    # vpsadbw gives 0x0000count16 in each 64-bit lane, which is fine.
    
    vmovdqu %ymm0, (%r11,%rcx,8)

    add     $4, %rcx
    jmp     .Lvector

.Ldone:
    vzeroupper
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
.Llowmask: .quad 0x0101010101010101, 0x0101010101010101, 0x0101010101010101, 0x0101010101010101
