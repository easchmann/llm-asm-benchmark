    .text
    .globl popcount
    .type popcount, @function
popcount:
    pushq   %rbx
    movq    %rsi, %rbx          # rbx = a pointer
    movq    %rdx, %rcx          # rcx = counts pointer (we use rcx for tail, rdx kept for vector loop)
    
    # Compute vec_chunks = n >> 2 and tail = n & 3
    movq    %rdi, %r8           # r8 = n
    shrq    $2, %r8             # r8 = vec_chunks
    movq    %rdi, %r9
    andq    $3, %r9             # r9 = tail

    testq   %r8, %r8
    je      .tail_loop

    # Setup end pointer for vector loop: a + vec_chunks*32
    movq    %rbx, %r10
    shlq    $5, %r8             # r8 *= 32
    addq    %r8, %r10           # r10 = end pointer

    # Vector loop
.align 16
.vector_loop:
    vmovdqu (%rbx), %ymm0       # load 4 64-bit words
    vmovdqu (%rbx), %ymm1

    # popcount per byte via nibble lookup table
    vpsrlq   $4, %ymm0, %ymm2   # high nibbles
    vpand    $0x0f0f0f0f0f0f0f0f, %ymm0, %ymm3  # low nibbles
    vpand    $0x0f0f0f0f0f0f0f0f, %ymm2, %ymm2

    # lookup table constant in .rodata
    leaq    .Lpopcnt_lookup(%rip), %rax
    vpbroadcastd (%rax), %ymm4  # broadcast 16-byte table (but only low 16 bytes matter in shuffle)

    vpshufb  %ymm2, %ymm4, %ymm5   # high nibble counts
    vpshufb  %ymm3, %ymm4, %ymm6   # low nibble counts
    vpaddb   %ymm5, %ymm6, %ymm7    # per-byte popcounts

    # Now horizontally sum bytes in each 64-bit lane
    vpsadbw  %ymm0, %ymm7, %ymm7    # sum bytes in each lane (8 bytes per lane) -> 64-bit sums per lane

    vmovdqu  %ymm7, (%rcx)          # store 4 counts

    addq    $32, %rbx
    addq    $32, %rcx
    cmpq    %r10, %rbx
    jne     .vector_loop

.tail_loop:
    testq   %r9, %r9
    je      .done
.align 16
.tail_loop_body:
    movq    (%rbx), %rax
    popcnt  %rax, %rax
    movq    %rax, (%rcx)
    addq    $8, %rbx
    addq    $8, %rcx
    decq    %r9
    jne     .tail_loop_body

.done:
    popq    %rbx
    vzeroupper
    ret

.section .rodata
.align 16
.Lpopcnt_lookup:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
