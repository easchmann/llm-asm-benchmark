    .text
    .globl popcount
    .type popcount, @function

popcount:
    # Args: rdi = n, rsi = a, rdx = counts
    # n >= 1

    xor %ecx, %ecx          # i = 0
    mov %rdi, %r11          # save original n

    # Check if we can process 4 at a time
    cmp $4, %rdi
    jl  .Lscalar_loop

.Lvector_loop:
    # Process 4 elements: a[i]..a[i+3]
    vmovdqu (%rsi,%rcx,8), %ymm0

    # Popcount each 64-bit element
    # Step 1: x - ((x>>1) & 0x5555...)
    vmovdqa %ymm0, %ymm1
    vpsrlq $1, %ymm0, %ymm0
    vmovdqa .Lmask_low(%rip), %ymm2
    vpand %ymm2, %ymm0, %ymm0
    vpsubq %ymm0, %ymm1, %ymm0

    # Step 2: groups of 4 bits
    vmovdqa .Lmask_mid(%rip), %ymm1
    vpand %ymm1, %ymm0, %ymm2
    vpsrlq $2, %ymm0, %ymm0
    vpand %ymm1, %ymm0, %ymm0
    vpaddq %ymm2, %ymm0, %ymm0

    # Step 3: groups of 8 bits
    vmovdqa .Lmask_high(%rip), %ymm1
    vpand %ymm1, %ymm0, %ymm2
    vpsrlq $4, %ymm0, %ymm0
    vpand %ymm1, %ymm0, %ymm0
    vpaddq %ymm2, %ymm0, %ymm0

    # Sum bytes within each 64-bit lane using vpsadbw
    vpxor %ymm1, %ymm1, %ymm1
    vpsadbw %ymm1, %ymm0, %ymm0

    # Store results
    vmovdqu %ymm0, (%rdx,%rcx,8)

    add $4, %rcx
    mov %r11, %rax
    sub %rcx, %rax
    cmp $4, %rax
    jge .Lvector_loop

    # Remaining elements: rcx = index, rax = remaining count
    mov %rax, %rdi        # remaining count = n - i
    test %rdi, %rdi
    jz  .Ldone

.Lscalar_loop:
    mov (%rsi,%rcx,8), %rax
    # popcount using bit tricks
    mov %rax, %r8
    shr $1, %r8
    movabs $0x5555555555555555, %r9
    and %r9, %r8
    sub %r8, %rax

    mov %rax, %r8
    movabs $0x3333333333333333, %r9
    mov %rax, %r10
    and %r9, %r10
    shr $2, %r8
    and %r9, %r8
    add %r10, %r8
    mov %r8, %rax

    mov %rax, %r8
    movabs $0x0F0F0F0F0F0F0F0F, %r9
    mov %rax, %r10
    and %r9, %r10
    shr $4, %r8
    and %r9, %r8
    add %r10, %r8
    mov %r8, %rax

    movabs $0x0101010101010101, %r9
    imul %r9, %rax
    shr $56, %rax

    mov %rax, (%rdx,%rcx,8)
    inc %rcx
    dec %rdi
    jnz .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 32
.Lmask_low:
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
    .quad 0x5555555555555555
.Lmask_mid:
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
    .quad 0x3333333333333333
.Lmask_high:
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F
