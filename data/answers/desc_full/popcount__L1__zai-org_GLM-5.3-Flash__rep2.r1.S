# void popcount(long n, const unsigned long *a, long *counts)
# GNU assembler, AT&T syntax, System V x86-64 Linux
#
# Vectorized with AVX2:
#   - Process 4 uint64 values (32 bytes) per iteration.
#   - Per-byte popcount via nibble lookup with vpshufb (table replicated
#     in both 128-bit lanes), followed by vpaddb.
#   - Per-64-bit-lane byte sums via vpsadbw against zero, giving the
#     popcount of each 64-bit element directly as a 64-bit value that
#     is stored into counts.
#   - Tail elements (< 4 remaining) handled by a scalar SWAR popcount.
#
# Callee-saved registers (rbx, r12-r15, rbp) are preserved.

    .text
    .globl  popcount
    .type   popcount, @function
popcount:
    # rdi = n (elements), rsi = a, rdx = counts
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    leaq    (%rsi, %rdi, 8), %r9        # r9 = one-past-the-end of a
    movq    %rsi, %r8                   # r8 = read cursor

    vpxor   %ymm3, %ymm3, %ymm3         # ymm3 = zero (for vpsadbw)
    vmovdqa .Lpopc_tbl(%rip), %ymm5     # nibble popcount table (x2 lanes)
    vmovdqa .Lmask0f(%rip), %ymm4       # 0x0f per byte

.Lvec_loop:
    leaq    32(%r8), %rcx               # need 32 bytes available
    cmpq    %r9, %rcx
    ja      .Ltail

    vmovdqu (%r8), %ymm0                # 32 bytes = 4 uint64 lanes
    vpsrlw  $4, %ymm0, %ymm1            # each byte >> 4 (plus garbage in high nibble)
    vpand   %ymm4, %ymm1, %ymm1         # high nibbles of each byte
    vpand   %ymm4, %ymm0, %ymm0         # low nibbles of each byte
    vpshufb %ymm1, %ymm5, %ymm1         # popcount(high nibble) per byte
    vpshufb %ymm0, %ymm5, %ymm0         # popcount(low nibble) per byte
    vpaddb  %ymm1, %ymm0, %ymm0         # popcount(byte) per byte
    vpsadbw %ymm3, %ymm0, %ymm0         # sum of 8 bytes per qword = popcount(u64)
                                        # (result value zero-extends into the qword)
    vmovdqu %ymm0, (%rdx)               # store 4 counts (64-bit each)
    addq    $32, %rdx
    movq    %rcx, %r8
    jmp     .Lvec_loop

.Ltail:
    cmpq    %r9, %r8
    jae     .Ldone

    movabsq $0x5555555555555555, %rbx
    movabsq $0x3333333333333333, %r10
    movabsq $0x0f0f0f0f0f0f0f0f, %r12
    movabsq $0x0101010101010101, %r13

.Lscalar_loop:
    movq    (%r8), %rax
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %rbx, %rcx
    subq    %rcx, %rax                  # pairs
    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r10, %rax
    andq    %r10, %rcx
    addq    %rcx, %rax                  # nibbles
    movq    %rax, %rcx
    shrq    $4, %rcx
    addq    %rcx, %rax
    andq    %r12, %rax                  # bytes
    imulq   %r13, %rax
    shrq    $56, %rax                   # total popcount
    movq    %rax, (%rdx)
    addq    $8, %r8
    addq    $8, %rdx
    cmpq    %r9, %r8
    jb      .Lscalar_loop

.Ldone:
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size   popcount, .-popcount

    .section .rodata
    .align 32
.Lpopc_tbl:
    # popcount(nibble) lookup table, replicated for both 128-bit lanes
    .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte   0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

    .align 32
.Lmask0f:
    .long   0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f
    .long   0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f, 0x0f0f0f0f
