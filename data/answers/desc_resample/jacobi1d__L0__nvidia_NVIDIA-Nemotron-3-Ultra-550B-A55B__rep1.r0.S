.globl jacobi1d
.type jacobi1d, @function
.section .text
jacobi1d:
    /* Load constant 1/3 into ymm3 (broadcast) */
    vmovsd  xmm3, .LC1_3(%rip)
    vbroadcastsd ymm3, xmm3

    /* Outer loop over tsteps (rdi) */
.Louter_loop:
    /* ---------- First inner loop: B from A ---------- */
    /* src = A (rdx), dst = B (rcx) */
    mov     r9, rdx            /* r9 = src base pointer */
    mov     r10, rcx           /* r10 = dst base pointer */
    mov     r8, rsi            /* r8 = n */
    sub     r8, 2              /* r8 = n-2 */
    mov     r11, r8            /* r11 = n-2 (save for remainder) */
    shr     r8, 2              /* r8 = (n-2)/4 vector count */
    test    r8, r8
    jz      .Lremainder_AB

.Lvec_loop_AB:
    vmovupd ymm0, [r9]         /* vlow  = src[i-1 .. i+2] */
    vmovupd ymm1, [r9+8]       /* vmid  = src[i   .. i+3] */
    vmovupd ymm2, [r9+16]      /* vhigh = src[i+1 .. i+4] */
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm0, ymm0, ymm3   /* multiply by 1/3 */
    vmovupd [r10+8], ymm0      /* store to dst[i .. i+3] */
    add     r9, 32             /* advance src by 4 doubles */
    add     r10, 32            /* advance dst by 4 doubles */
    dec     r8
    jnz     .Lvec_loop_AB

.Lremainder_AB:
    mov     r8, r11
    and     r8, 3              /* r8 = (n-2) % 4 */
    test    r8, r8
    jz      .Ldone_AB

.Lscalar_loop_AB:
    vmovsd  xmm0, [r9]         /* src[i-1] */
    vaddsd  xmm0, xmm0, [r9+8] /* + src[i]   */
    vaddsd  xmm0, xmm0, [r9+16]/* + src[i+1] */
    vmulsd  xmm0, xmm0, xmm3   /* * 1/3 */
    vmovsd  [r10+8], xmm0      /* dst[i] */
    add     r9, 8
    add     r10, 8
    dec     r8
    jnz     .Lscalar_loop_AB

.Ldone_AB:

    /* ---------- Second inner loop: A from B ---------- */
    /* src = B (rcx), dst = A (rdx) */
    mov     r9, rcx            /* r9 = src base pointer */
    mov     r10, rdx           /* r10 = dst base pointer */
    mov     r8, rsi            /* r8 = n */
    sub     r8, 2              /* r8 = n-2 */
    mov     r11, r8            /* r11 = n-2 (save for remainder) */
    shr     r8, 2              /* r8 = (n-2)/4 vector count */
    test    r8, r8
    jz      .Lremainder_BA

.Lvec_loop_BA:
    vmovupd ymm0, [r9]
    vmovupd ymm1, [r9+8]
    vmovupd ymm2, [r9+16]
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm0, ymm0, ymm3
    vmovupd [r10+8], ymm0
    add     r9, 32
    add     r10, 32
    dec     r8
    jnz     .Lvec_loop_BA

.Lremainder_BA:
    mov     r8, r11
    and     r8, 3
    test    r8, r8
    jz      .Ldone_BA

.Lscalar_loop_BA:
    vmovsd  xmm0, [r9]
    vaddsd  xmm0, xmm0, [r9+8]
    vaddsd  xmm0, xmm0, [r9+16]
    vmulsd  xmm0, xmm0, xmm3
    vmovsd  [r10+8], xmm0
    add     r9, 8
    add     r10, 8
    dec     r8
    jnz     .Lscalar_loop_BA

.Ldone_BA:

    /* Decrement tsteps and loop */
    dec     rdi
    jnz     .Louter_loop

    ret

.section .rodata
.align 8
.LC1_3:
    .quad 0x3FD5555555555555   /* 1.0/3.0 as double */

.size jacobi1d, .-jacobi1d
