    .text
    .globl popcount
    .type popcount, @function

    .rodata
    .align 16
.Lpopcount_lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4   # popcount for 4-bit nibbles

    .text
popcount:
    # Save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp

    # rdi = n, rsi = a, rdx = counts
    movq    %rdi, %r15          # keep original n in r15
    movq    %rsi, %rbx          # a pointer in rbx
    movq    %rdx, %r12          # counts pointer in r12

    # Vector loop: process 4 elements at a time while n >= 4
    movq    %r15, %rax
    andq    $-4, %rax           # rax = n_vec (largest multiple of 4 <= n)
    xorl    %ecx, %ecx          # i = 0

    leaq    .Lpopcount_lut(%rip), %r13   # LUT address

    # Load 16-byte mask for vpshufb: we need 0x0F per byte
    # We'll construct in xmm8 later via vpbroadcastb, but we can use a constant
    vmovdqa .Lmask_low(%rip), %xmm8       # 0x0F repeated 16 times

    testq   %rax, %rax
    jz      .Lscalar_tail

.Lvector_loop:
    # Load 4 uint64 (32 bytes) into ymm0
    vmovdqu (%rbx,%rcx,8), %ymm0

    # Duplicate each byte into high and low nibbles:
    # First, get low nibbles: v & 0x0F0F...
    vpand   %ymm0, %ymm8, %ymm1
    # Then get high nibbles: (v >> 4) & 0x0F0F...
    vpsrlq  $4, %ymm0, %ymm2
    vpand   %ymm2, %ymm8, %ymm2

    # Lookup nibble popcounts, low nibbles
    vpshufb %ymm1, %ymm8, %ymm3   # note: we reuse ymm8 as lookup table? no, need separate
    # Actually, need a proper LUT vector in ymm. Let's load LUT into ymm9.
    vmovdqa .Lpopcount_lut(%rip), %ymm9
    vpshufb %ymm1, %ymm9, %ymm3
    vpshufb %ymm2, %ymm9, %ymm4

    # Add the two results
    vpaddb  %ymm4, %ymm3, %ymm5

    # Now sum bytes in each 64-bit lane (4 lanes)
    # vpsadbw with zero gives total of 8 bytes per 64-bit chunk.
    vpxor   %ymm6, %ymm6, %ymm6
    vpsadbw %ymm6, %ymm5, %ymm5

    # ymm5 now contains 64-bit popcounts for the 4 lanes
    vmovdqu %ymm5, (%r12,%rcx,8)

    addq    $4, %rcx
    cmpq    %rax, %rcx
    jl      .Lvector_loop

.Lscalar_tail:
    # remaining = n - n_vec, compute in rax
    movq    %r15, %rax
    subq    %rax, %rax           # clear rax
    movq    %r15, %r14
    andq    $-4, %r14            # r14 = n_vec
    subq    %r14, %r15           # r15 = remaining tail count (0..3)
    jz      .Ldone                # if 0, done

    # pointer to current a element: a + n_vec
    movq    %rbx, %rsi
    leaq    (%rbx,%r14,8), %rsi
    # pointer to current counts element: counts + n_vec
    movq    %r12, %rdi
    leaq    (%r12,%r14,8), %rdi

.Ltail_loop:
    movq    (%rsi), %rax          # v = *a
    xorl    %ecx, %ecx            # c = 0
.Lcount_loop:
    testq   %rax, %rax
    jz      .Lstore_count
    leaq    -1(%rax), %rdx        # v-1
    andq    %rdx, %rax            # v &= v-1
    incl    %ecx
    jmp     .Lcount_loop
.Lstore_count:
    movslq  %ecx, %rcx
    movq    %rcx, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decl    %r15
    jnz     .Ltail_loop

.Ldone:
    # Restore callee-saved registers
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .section .rodata
    .align 32
.Lmask_low:
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

    .section .note.GNU-stack,"",@progbits
