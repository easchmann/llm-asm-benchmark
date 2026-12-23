.section .rodata
.align 32
one_third:
    .double 1.0/3.0

.section .text
.globl jacobi1d
.type jacobi1d, @function
jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    vbroadcastsd ymm4, one_third(%rip)   /* ymm4 = 1/3 */
    vmovsd     xmm5, xmm4                /* xmm5 = 1/3 for scalar */

    test rdi, rdi
    jz .Lend

.Louter:
    /* ---------- Phase 1: B from A ---------- */
    mov rax, rsi
    sub rax, 2               /* n-2 */
    shr rax, 2               /* (n-2)/4 */
    test rax, rax
    jz .Lscalar_B

    mov r8, 1                /* i = 1 */
.Lvec_B:
    vmovupd ymm0, [rdx + r8*8 - 8]   /* A[i-1] */
    vmovupd ymm1, [rdx + r8*8]       /* A[i]   */
    vmovupd ymm2, [rdx + r8*8 + 8]   /* A[i+1] */
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm0, ymm0, ymm4
    vmovupd [rcx + r8*8], ymm0       /* B[i] */
    add r8, 4
    dec rax
    jnz .Lvec_B

.Lscalar_B:
    mov r9, rsi
    sub r9, 2                /* r9 = n-2 */
    cmp r8, r9
    jg .Lphase1_done
.Lscalar_B_loop:
    vmovsd  xmm0, [rdx + r8*8 - 8]
    vaddsd  xmm0, xmm0, [rdx + r8*8]
    vaddsd  xmm0, xmm0, [rdx + r8*8 + 8]
    vmulsd  xmm0, xmm0, xmm5
    vmovsd  [rcx + r8*8], xmm0
    inc r8
    cmp r8, r9
    jle .Lscalar_B_loop

.Lphase1_done:
    /* ---------- Phase 2: A from B ---------- */
    mov rax, rsi
    sub rax, 2
    shr rax, 2
    test rax, rax
    jz .Lscalar_A

    mov r8, 1
.Lvec_A:
    vmovupd ymm0, [rcx + r8*8 - 8]   /* B[i-1] */
    vmovupd ymm1, [rcx + r8*8]       /* B[i]   */
    vmovupd ymm2, [rcx + r8*8 + 8]   /* B[i+1] */
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vmulpd  ymm0, ymm0, ymm4
    vmovupd [rdx + r8*8], ymm0       /* A[i] */
    add r8, 4
    dec rax
    jnz .Lvec_A

.Lscalar_A:
    mov r9, rsi
    sub r9, 2
    cmp r8, r9
    jg .Lphase2_done
.Lscalar_A_loop:
    vmovsd  xmm0, [rcx + r8*8 - 8]
    vaddsd  xmm0, xmm0, [rcx + r8*8]
    vaddsd  xmm0, xmm0, [rcx + r8*8 + 8]
    vmulsd  xmm0, xmm0, xmm5
    vmovsd  [rdx + r8*8], xmm0
    inc r8
    cmp r8, r9
    jle .Lscalar_A_loop

.Lphase2_done:
    dec rdi
    jnz .Louter

.Lend:
    ret

.size jacobi1d, .-jacobi1d
