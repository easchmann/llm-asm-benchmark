.text
.globl scal
.type scal, @function
scal:
    /* rdi = n, xmm0 = a, rsi = x */
    testq   %rdi, %rdi
    jle     .Lend

    /* Broadcast scalar a to all 4 lanes of ymm0 */
    vbroadcastsd .LC0(%rip), %ymm0   # Actually we want to broadcast xmm0, not memory
    /* Correct broadcast: */
    vbroadcastsd %xmm0, %ymm0

    movq    %rdi, %rcx       # rcx = remaining count
    shrq    $3, %rcx         # rcx = n / 8 (number of 4-double vectors)
    testq   %rcx, %rcx
    je      .Lremainder_start

    /* Align destination to 32-byte boundary if needed */
    movq    %rsi, %rax
    andq    $31, %rax
    testq   %rax, %rax
    je      .Lvector_aligned

    /* Misaligned: process leading elements until aligned */
    negq    %rax
    shrq    $3, %rax         # number of doubles to process (rax = (32 - misalign)/8)
    cmpq    %rcx, %rax
    cmova   %rcx, %rax       # don't process more than total vectors
    testq   %rax, %rax
    je      .Lvector_aligned
    subq    %rax, %rcx
.Lalign_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    decq    %rax
    jne     .Lalign_loop
    testq   %rcx, %rcx
    je      .Lremainder_start

.Lvector_aligned:
    /* Main vector loop: process 4 doubles per iteration (aligned) */
    /* Use unrolled loop for better throughput */
    movq    %rcx, %rax
    andq    $3, %rax         # remainder vectors for unroll
    shrq    $2, %rcx         # rcx = number of 4-vector chunks
    testq   %rcx, %rcx
    je      .Lvector_remainder

.Lvector_loop4:
    vmovapd (%rsi), %ymm1
    vmovapd 32(%rsi), %ymm2
    vmovapd 64(%rsi), %ymm3
    vmovapd 96(%rsi), %ymm4
    vmulpd  %ymm0, %ymm1, %ymm1
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm0, %ymm3, %ymm3
    vmulpd  %ymm0, %ymm4, %ymm4
    vmovapd %ymm1, (%rsi)
    vmovapd %ymm2, 32(%rsi)
    vmovapd %ymm3, 64(%rsi)
    vmovapd %ymm4, 96(%rsi)
    addq    $128, %rsi
    decq    %rcx
    jne     .Lvector_loop4

.Lvector_remainder:
    testq   %rax, %rax
    je      .Lremainder_start
.Lvector_rem_loop:
    vmovapd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovapd %ymm1, (%rsi)
    addq    $32, %rsi
    decq    %rax
    jne     .Lvector_rem_loop

.Lremainder_start:
    /* Process remaining 1-7 doubles with scalar code */
    movq    %rdi, %rcx
    andq    $7, %rcx         # rcx = n % 8
    testq   %rcx, %rcx
    je      .Lend

    /* Move scalar a to xmm1 for scalar mulsd */
    vmovsd  %xmm0, %xmm1
.Lscalar_loop:
    vmulsd  (%rsi), %xmm1, %xmm2
    vmovsd  %xmm2, (%rsi)
    addq    $8, %rsi
    decq    %rcx
    jne     .Lscalar_loop

.Lend:
    vzeroupper
    ret

.size scal, .-scal
