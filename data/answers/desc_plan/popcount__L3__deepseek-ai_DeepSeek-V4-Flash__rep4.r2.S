    .text
    .globl popcount
    .type popcount, @function
popcount:
    pushq   %rbx
    movq    %rsi, %rbx          # rbx = a pointer
    movq    %rdx, %rcx          # rcx = counts pointer
    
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

    # Load constants
    leaq    .Lpopcnt_lookup(%rip), %rax
    vmovdqu (%rax), %xmm4       # load 16-byte lookup table
    vmovdqa .Lmask_lo(%rip), %ymm5   # mask for low nibble extraction
    
    # Vector loop
.align 16
.vector_loop:
    vmovdqu (%rbx), %ymm0       # load 4 64-bit words

    # popcount per byte via nibble lookup table
    vpsrlq   $4, %ymm0, %ymm1   # high nibbles
    vpand    %ymm5, %ymm0, %ymm2  # low nibbles masked
    vpand    %ymm5, %ymm1, %ymm1  # high nibbles masked

    vpshufb  %ymm1, %ymm4, %ymm3   # high nibble counts
    vpshufb  %ymm2, %ymm4, %ymm4a  # low nibble counts
    vpaddb   %ymm3, %ymm4a, %ymm6  # per-byte popcounts

    # Horizontal sum of bytes within each 64-bit lane
    # Use shift-and-add approach
    vpsrlq   $8, %ymm6, %ymm7
    vpaddb   %ymm6, %ymm7, %ymm6
    vpsrlq   $16, %ymm6, %ymm7
    vpaddb   %ymm6, %ymm7, %ymm6
    vpsrlq   $32, %ymm6, %ymm7
    vpaddb   %ymm6, %ymm7, %ymm6
    
    # Now mask to get only the low byte of each 64-bit lane
    vmovdqa  .Lmask_byte(%rip), %ymm7
    vpand    %ymm7, %ymm6, %ymm6

    vmovdqu  %ymm6, (%rcx)          # store 4 counts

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
.align 32
.Lmask_lo:
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
.align 32
.Lmask_byte:
    .quad 0x00000000000000ff
    .quad 0x00000000000000ff
    .quad 0x00000000000000ff
    .quad 0x00000000000000ff
