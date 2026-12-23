.section .text
.balign 32
.globl scal
.type scal, @function

scal:
    # void scal(long n, double a, double *x)
    # RDI = n, XMM0 = a, RDX = x

    # Broadcast scalar 'a' to all 4 lanes of YMM0
    vbroadcastsd    %xmm0, %ymm0

    # Check if we have at least 16 elements for the unrolled loop
    cmpq    $16, %rdi
    jl      .Lrem_4

.Lloop_16:
    # Load 4 YMM vectors (16 doubles)
    vmovupd (%rdx), %ymm1
    vmovupd 32(%rdx), %ymm2
    vmovupd 64(%rdx), %ymm3
    vmovupd 96(%rdx), %ymm4

    # Multiply by broadcasted 'a'
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4

    # Store results
    vmovupd %ymm1, (%rdx)
    vmovupd %ymm2, 32(%rdx)
    vmovupd %ymm3, 64(%rdx)
    vmovupd %ymm4, 96(%rdx)

    # Advance pointer by 16 * 8 = 128 bytes
    addq    $128, %rdx
    # Decrement count by 16
    subq    $16, %rdi
    # Loop while n >= 16
    cmpq    $16, %rdi
    jge     .Lloop_16

.Lrem_4:
    # Process remainder in chunks of 4 (one YMM register)
    cmpq    $4, %rdi
    jl      .Lrem_1

.Lloop_4:
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rdx)

    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .Lloop_4

.Lrem_1:
    # Process final 1-3 elements scalarly
    testq   %rdi, %rdi
    jz      .Lend

.Lloop_1:
    vmovsd  (%rdx), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rdx)

    addq    $8, %rdx
    decq    %rdi
    jnz     .Lloop_1

.Lend:
    # Clean up upper YMM state for ABI compliance
    vzeroupper
    ret

.size scal, .-scal
