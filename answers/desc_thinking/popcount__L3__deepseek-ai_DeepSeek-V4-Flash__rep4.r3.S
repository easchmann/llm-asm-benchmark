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
    vmovdqa .Lpopcount_lookup(%rip), %ymm4  # byte popcount lookup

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

    # Now each byte holds popcount of that byte (0-8)
    # Use vpshufb to lookup popcount for each byte, but since we already have
    # counts, we just need to sum them within each 64-bit lane.
    # We'll use the technique: multiply each byte by 0x0101010101010101
    # and sum via vpmaddubsw then horizontal add.
    
    # Multiply bytes by 1 and add adjacent pairs using vpmaddubsw
    # Load 1s in all bytes of a vector
    vpcmpeqd %ymm6, %ymm6, %ymm6
    vpsrlq   $63, %ymm6, %ymm6   # all bits = 1
    
    vpmaddubsw %ymm6, %ymm0, %ymm0  # sum adjacent bytes to 16-bit values
    # Now ymm0 has 16-bit sums (max 16 per pair, total max 64 per lane)
    
    # Sum 16-bit pairs to 32-bit
    vpsrlw $8, %ymm0, %ymm5
    vpand  .Lwordmask(%rip), %ymm0, %ymm0
    vpand  .Lwordmask(%rip), %ymm5, %ymm5
    vpaddw %ymm5, %ymm0, %ymm0
    
    # Now we have 32-bit sums, sum pairs to 64-bit
    vpsrld $16, %ymm0, %ymm5
    vpand  .Ldwordmask(%rip), %ymm0, %ymm0
    vpand  .Ldwordmask(%rip), %ymm5, %ymm5
    vpaddd %ymm5, %ymm0, %ymm0
    
    # Now each 64-bit lane contains the total popcount for that element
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
.align 16
.Lwordmask: .quad 0x00ff00ff00ff00ff, 0x00ff00ff00ff00ff, 0x00ff00ff00ff00ff, 0x00ff00ff00ff00ff
.Ldwordmask: .quad 0x0000ffff0000ffff, 0x0000ffff0000ffff, 0x0000ffff0000ffff, 0x0000ffff0000ffff
