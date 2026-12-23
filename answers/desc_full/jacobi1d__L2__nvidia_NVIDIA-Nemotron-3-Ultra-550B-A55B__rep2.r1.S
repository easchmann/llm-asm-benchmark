.code64
.section .rodata
.align 32
one_third:
    .quad 0x3fd5555555555555   # 1.0/3.0 as IEEE-754 double

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    vbroadcastsd ymm4, one_third(%rip)   /* ymm4 = [1/3, 1/3, 1/3, 1/3] */
    vmovsd     xmm5, xmm4                /* xmm5 = 1/3 (scalar) */

    test rdi, rdi
    jz .Lend

.Louter:
    /* ---------- Phase 1: B[i] = (A[i-1] + A[i] + A[i+1]) / 3 ---------- */
    mov rax, rsi
    sub rax, 2               /* n-2 */
    shr rax, 2               /* (n-2)/4  -> number of 4-element vectors */
    test rax, rax
    jz .Lscalar_B

    mov r8, 1                /* i = 1 */
.Lvec_B:
    vmovupd [rdx + r8*8 - 8], %ymm0    /* A[i-1] */
    vmovupd [rdx + r8*8], %ymm1        /* A[i]   */
    vmovupd [rdx + r8*8 + 8], %ymm2    /* A[i+1] */
    vaddpd  %ymm1, %ymm0, %ymm0        /* ymm0 = A[i-1] + A[i] */
    vaddpd  %ymm2, %ymm0, %ymm0        /* ymm0 += A[i+1] */
    vmulpd  %ymm4, %ymm0, %ymm0        /* ymm0 *= 1/3 */
    vmovupd %ymm0, [rcx + r8*8]        /* B[i] */
    add r8, 4
    dec rax
    jnz .Lvec_B

.Lscalar_B:
    mov r9, rsi
    sub r9, 2                /* r9 = n-2 (last interior index) */
    cmp r8, r9
    jg .Lphase1_done
.Lscalar_B_loop:
    vmovsd  [rdx + r8*8 - 8], %xmm0
    vaddsd  [rdx + r8*8], %xmm0, %xmm0
    vaddsd  [rdx + r8*8 + 8], %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, [rcx + r8*8]
    inc r8
    cmp r8, r9
    jle .Lscalar_B_loop

.Lphase1_done:
    /* ---------- Phase 2: A[i] = (B[i-1] + B[i] + B[i+1]) / 3 ---------- */
    mov rax, rsi
    sub rax, 2
    shr rax, 2
    test rax, rax
    jz .Lscalar_A

    mov r8, 1
.Lvec_A:
    vmovupd [rcx + r8*8 - 8], %ymm0    /* B[i-1] */
    vmovupd [rcx + r8*8], %ymm1        /* B[i]   */
    vmovupd [rcx + r8*8 + 8], %ymm2    /* B[i+1] */
    vaddpd  %ymm1, %ymm0, %ymm0        /* ymm0 = B[i-1] + B[i] */
    vaddpd  %ymm2, %ymm0, %ymm0        /* ymm0 += B[i+1] */
    vmulpd  %ymm4, %ymm0, %ymm0        /* ymm0 *= 1/3 */
    vmovupd %ymm0, [rdx + r8*8]        /* A[i] */
    add r8, 4
    dec rax
    jnz .Lvec_A

.Lscalar_A:
    mov r9, rsi
    sub r9, 2
    cmp r8, r9
    jg .Lphase2_done
.Lscalar_A_loop:
    vmovsd  [rcx + r8*8 - 8], %xmm0
    vaddsd  [rcx + r8*8], %xmm0, %xmm0
    vaddsd  [rcx + r8*8 + 8], %xmm0, %xmm0
    vmulsd  %xmm5, %xmm0, %xmm0
    vmovsd  %xmm0, [rdx + r8*8]
    inc r8
    cmp r8, r9
    jle .Lscalar_A_loop

.Lphase2_done:
    dec rdi
    jnz .Louter

.Lend:
    ret

.size jacobi1d, .-jacobi1d
