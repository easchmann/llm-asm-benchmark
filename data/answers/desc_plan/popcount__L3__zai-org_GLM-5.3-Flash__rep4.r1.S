# popcount(long n, const unsigned long *a, long *counts)
# GNU assembler, AT&T syntax, System V x86-64 Linux, AVX2 (no AVX-512).
#
# rdi = n (>= 1), rsi = a, rdx = counts.
# All registers used are caller-saved; no stack frame needed.

    .text
    .globl popcount
    .type  popcount, @function
popcount:
    # rcx = number of full 4-element blocks (n >> 2), rax = tail count (n & 3)
    movq   %rdi, %rcx
    shrq   $2, %rcx                  # rcx = n >> 2
    movq   %rdi, %rax
    andl   $3, %eax                  # rax = n & 3

    # Build constants (once, before any loop)
    vpbroadcastq m55(%rip), %ymm4    # 0x5555555555555555 per qword
    vpbroadcastq m33(%rip), %ymm5    # 0x3333333333333333 per qword
    vpbroadcastq m0f(%rip), %ymm6    # 0x0f0f0f0f0f0f0f0f per qword
    vpxor  %ymm2, %ymm2, %ymm2       # permanent zero for vpsadbw

    # Skip the vector loop entirely when there are no full 4-element blocks
    # (n < 4). The loop body must never run with rcx == 0.
    testq  %rcx, %rcx
    jz     .Ltail

    # ---- Vector loop: exactly rcx iterations, 4 elements per iteration ----
.Lvec:
    vmovdqu (%rsi), %ymm0            # load a[4k..4k+3]
    # step 1: x -= (x >> 1) & 0x5555...
    vpsrlq $1, %ymm0, %ymm1
    vpand  %ymm4, %ymm1, %ymm1
    vpsubq %ymm1, %ymm0, %ymm0
    # step 2: x = (x & 0x3333...) + ((x >> 2) & 0x3333...)
    vpsrlq $2, %ymm0, %ymm1
    vpand  %ymm5, %ymm1, %ymm1
    vpand  %ymm5, %ymm0, %ymm0
    vpaddq %ymm1, %ymm0, %ymm0
    # step 3: x = (x + (x >> 4)) & 0x0f0f...
    vpsrlq $4, %ymm0, %ymm1
    vpaddq %ymm1, %ymm0, %ymm0
    vpand  %ymm6, %ymm0, %ymm0
    # step 4: per-byte sums -> per-qword popcount (0..64) in each qword
    vpsadbw %ymm2, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx)            # store counts[4k..4k+3]
    addq   $32, %rsi
    addq   $32, %rdx
    decq   %rcx
    jnz    .Lvec

    # ---- Scalar tail loop: 1 element per iteration (8 bytes), 0..3 times ----
.Ltail:
    testq %rax, %rax
    jz    .Ldone
    movq  (%rsi), %r8                # x = a[i]
    movabs $0x5555555555555555, %r9
    movq  %r8, %r10
    shrq  $1, %r10
    andq  %r9, %r10
    subq  %r10, %r8                  # x -= (x>>1) & 0x5555...
    movabs $0x3333333333333333, %r9
    movq  %r8, %r10
    shrq  $2, %r10
    andq  %r9, %r10
    andq  %r9, %r8
    addq  %r10, %r8                  # x = (x & 0x3333...) + ((x>>2) & 0x3333...)
    movq  %r8, %r10
    shrq  $4, %r10
    addq  %r10, %r8                  # x = x + (x >> 4)
    movabs $0x0f0f0f0f0f0f0f0f, %r9
    andq  %r9, %r8                   # x &= 0x0f0f...
    movabs $0x0101010101010101, %r9
    imulq %r9, %r8                   # x *= 0x0101... (byte sums in top byte)
    shrq  $56, %r8                   # popcount in low byte (0..64)
    movq  %r8, (%rdx)                # counts[i] = result
    addq  $8, %rsi
    addq  $8, %rdx
    decq  %rax
    jnz   .Ltail

.Ldone:
    vzeroupper
    ret

    .section .rodata
    .align 8
m55:
    .quad 0x5555555555555555
m33:
    .quad 0x3333333333333333
m0f:
    .quad 0x0f0f0f0f0f0f0f0f

    .section .note.GNU-stack,"",@progbits
