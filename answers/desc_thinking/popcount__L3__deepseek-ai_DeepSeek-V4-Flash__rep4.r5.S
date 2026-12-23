    .text
    .globl popcount
popcount:
    # rdi = n, rsi = a, rdx = counts
    test    %rdi, %rdi
    jle     .Lend
    
    # Save callee-saved registers
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r9           # r9 = n
    mov     %rsi, %r10          # r10 = a
    mov     %rdx, %r11          # r11 = counts

    # Process scalar remainder (n % 8)
    mov     %r9, %r8
    and     $7, %r8              # r8 = n % 8
    sub     %r8, %r9            # r9 = n - (n%8) = multiple of 8

    xor     %ecx, %ecx
.Lscalar:
    cmp     %r8, %rcx
    jge     .Lvector_setup
    mov     (%r10,%rcx,8), %rax
    # Use popcnt instruction for scalar
    popcnt  %rax, %rax
    mov     %rax, (%r11,%rcx,8)
    inc     %rcx
    jmp     .Lscalar

.Lvector_setup:
    cmp     $0, %r9
    je      .Ldone

    # Load constants for AVX2 popcount
    vmovdqa .Lmask1(%rip), %ymm1    # 0x5555555555555555
    vmovdqa .Lmask2(%rip), %ymm2    # 0x3333333333333333
    vmovdqa .Lmask3(%rip), %ymm3    # 0x0f0f0f0f0f0f0f0f

    xor     %ecx, %ecx
.Lvector:
    cmp     %r9, %rcx
    jge     .Ldone

    # Load 4 64-bit elements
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
    # Use vpsadbw to sum bytes within each qword lane
    vpxor  %ymm6, %ymm6, %ymm6
    vpsadbw %ymm6, %ymm0, %ymm0

    # Now each 64-bit lane contains the total popcount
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
