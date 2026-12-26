    .text
    .globl jacobi1d
    .type jacobi1d, @function

/* Constants */
    .section .rodata
    .align 32
three:
    .double 3.0, 3.0, 3.0, 3.0

    .text

jacobi1d:
    /* rdi = tsteps, rsi = n, rdx = A, rcx = B */
    /* Convert tsteps to number of half-steps (2 * tsteps) */
    add rdi, rdi                /* rdi = 2 * tsteps */

    /* Precompute vector end: r8 = 1 + ((n - 2) & -4) */
    lea rax, [rsi - 2]          /* rax = n - 2 */
    and rax, -4                 /* rax = (n-2) & ~3 */
    lea r8, [rax + 1]           /* r8 = 1 + ((n-2)&-4) */

    /* r9 = n - 1 (end of interior) */
    lea r9, [rsi - 1]

    /* Load 3.0 into ymm2 */
    vmovupd ymm2, [rip + three]

.halfstep_loop:
    /* Process one half-step: dst[1..n-2] = (src[i-1]+src[i]+src[i+1])/3 */
    mov rax, 1                  /* i = 1 */

    /* Vector part */
    cmp rax, r8
    jge .scalar_loop

.vector_loop:
    /* Load src[i-1..i+2], src[i..i+3], src[i+1..i+4] */
    vmovupd ymm0, [rdx + 8*rax - 8]   /* src[i-1..i+2] */
    vmovupd ymm1, [rdx + 8*rax]       /* src[i..i+3]   */
    vaddpd ymm0, ymm0, ymm1           /* tmp = src[i-1] + src[i] */

    vmovupd ymm1, [rdx + 8*rax + 8]   /* src[i+1..i+4] */
    vaddpd ymm0, ymm0, ymm1           /* tmp = sum of three */

    vdivpd ymm0, ymm0, ymm2           /* divide by 3.0 */
    vmovupd [rcx + 8*rax], ymm0       /* store to dst[i..i+3] */

    add rax, 4
    cmp rax, r8
    jl .vector_loop

.scalar_loop:
    cmp rax, r9
    jge .halfstep_done

    /* Scalar: dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0 */
    vmovsd xmm0, [rdx + 8*rax - 8]
    vaddsd xmm0, xmm0, [rdx + 8*rax]
    vaddsd xmm0, xmm0, [rdx + 8*rax + 8]
    vdivsd xmm0, xmm0, xmm2      /* lower 64 bits of ymm2 = 3.0 */
    vmovsd [rcx + 8*rax], xmm0

    inc rax
    jmp .scalar_loop

.halfstep_done:
    /* Swap source and destination */
    xchg rdx, rcx

    dec rdi
    jnz .halfstep_loop

    /* Clear upper parts of YMM registers before returning */
    vzeroupper
    ret

    .size jacobi1d, .-jacobi1d
