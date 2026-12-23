.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    /* Load constant 1/3 */
    vmovq   xmm6, .LC0(%rip)
    vbroadcastsd ymm6, xmm6

    /* Compute loop bounds: interior_end = n-2, vector_limit = n-5 */
    mov     r9, rsi          /* r9 = n */
    sub     r9, 2            /* r9 = n-2 (last interior index) */
    mov     r10, rsi
    sub     r10, 5           /* r10 = n-5 (last index for vector loop) */

    /* Outer loop over tsteps */
    test    rdi, rdi
    jz      .Lend
.Louter:
    /* ===== Step 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ===== */
    mov     r8, 1            /* i = 1 */
    cmp     r8, r10
    jg      .Lstep1_scalar

    /* Vectorized loop (4 doubles per iteration) */
    lea     r11, [rdx]       /* ptr_A = A (points to A[0] for i=1) */
    lea     rax, [rcx + 8]   /* ptr_B = B + 8 (points to B[1]) */
.Lvec1:
    vmovupd ymm0, [r11]          /* A[i-1 .. i+2] */
    vmovupd ymm1, [r11 + 8]      /* A[i .. i+3] */
    vmovupd ymm2, [r11 + 16]     /* A[i+1 .. i+4] */
    vaddpd  ymm3, ymm0, ymm1
    vaddpd  ymm3, ymm3, ymm2
    vmulpd  ymm3, ymm3, ymm6     /* multiply by 1/3 */
    vmovupd [rax], ymm3          /* store to B[i .. i+3] */
    add     r11, 32
    add     rax, 32
    add     r8, 4
    cmp     r8, r10
    jle     .Lvec1

.Lstep1_scalar:
    cmp     r8, r9
    jg      .Lstep1_done
.Lscalar1:
    vmovsd  xmm0, [rdx + r8*8 - 8]   /* A[i-1] */
    vmovsd  xmm1, [rdx + r8*8]       /* A[i] */
    vmovsd  xmm2, [rdx + r8*8 + 8]   /* A[i+1] */
    vaddsd  xmm0, xmm0, xmm1
    vaddsd  xmm0, xmm0, xmm2
    vmulsd  xmm0, xmm0, xmm6
    vmovsd  [rcx + r8*8], xmm0       /* B[i] */
    inc     r8
    cmp     r8, r9
    jle     .Lscalar1

.Lstep1_done:
    /* ===== Step 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ===== */
    mov     r8, 1
    cmp     r8, r10
    jg      .Lstep2_scalar

    lea     r11, [rcx]       /* ptr_B = B */
    lea     rax, [rdx + 8]   /* ptr_A = A + 8 */
.Lvec2:
    vmovupd ymm0, [r11]          /* B[i-1 .. i+2] */
    vmovupd ymm1, [r11 + 8]      /* B[i .. i+3] */
    vmovupd ymm2, [r11 + 16]     /* B[i+1 .. i+4] */
    vaddpd  ymm3, ymm0, ymm1
    vaddpd  ymm3, ymm3, ymm2
    vmulpd  ymm3, ymm3, ymm6
    vmovupd [rax], ymm3          /* store to A[i .. i+3] */
    add     r11, 32
    add     rax, 32
    add     r8, 4
    cmp     r8, r10
    jle     .Lvec2

.Lstep2_scalar:
    cmp     r8, r9
    jg      .Lstep2_done
.Lscalar2:
    vmovsd  xmm0, [rcx + r8*8 - 8]   /* B[i-1] */
    vmovsd  xmm1, [rcx + r8*8]       /* B[i] */
    vmovsd  xmm2, [rcx + r8*8 + 8]   /* B[i+1] */
    vaddsd  xmm0, xmm0, xmm1
    vaddsd  xmm0, xmm0, xmm2
    vmulsd  xmm0, xmm0, xmm6
    vmovsd  [rdx + r8*8], xmm0       /* A[i] */
    inc     r8
    cmp     r8, r9
    jle     .Lscalar2

.Lstep2_done:
    dec     rdi
    jnz     .Louter

.Lend:
    ret

.size jacobi1d, .-jacobi1d

.section .rodata
.align 8
.LC0:
    .double 0.33333333333333333333
