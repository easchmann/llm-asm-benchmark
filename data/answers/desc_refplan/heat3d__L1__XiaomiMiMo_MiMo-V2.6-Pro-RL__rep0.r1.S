/*
 * void heat3d(long tsteps, long n, double *A, double *B);
 *
 * Element (i,j,k) lives at offset 8*((i*n + j)*n + k);  k is the fastest index.
 *
 * The function performs tsteps full sweeps; every sweep consists of two
 * half-steps (A -> B and B -> A).  Only interior elements
 * (1 <= i,j,k <= n-2) are written, boundary elements stay untouched.
 *
 * Registers:
 *   rdi  half-steps left (2 * tsteps)
 *   rdx  source base pointer          (swapped with rcx after every half-step)
 *   rcx  destination base pointer
 *   rsi  n-1                          (k must satisfy k <= n-2)
 *   r10  8*n        (stride of one (i,j) line)
 *   r15  8*n*n      (stride of one i plane)
 *   r8   j iterations left in the current plane (n-2)
 *   r9   i iterations left                      (n-2)
 *   rax  &source (i,j,0)          r14 &dest (i,j,0)
 *   rbx  &source (i-1,j,0)        rbp &source (i+1,j,0)
 *   r12  &source (i,j-1,0)        r13 &source (i,j+1,0)
 *   r11  k counter (vector body: end index of the 4 element block)
 *   ymm15 / xmm15  0.125
 */

    .text
    .globl  heat3d
    .type   heat3d, @function

heat3d:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    vbroadcastsd .LC0(%rip), %ymm15

    movq    %rsi, %r10
    shlq    $3, %r10                    /* r10 = 8*n       */
    movq    %r10, %r15
    imulq   %rsi, %r15                  /* r15 = 8*n*n     */
    decq    %rsi                        /* rsi = n-1       */
    leaq    (%rdi,%rdi), %rdi           /* 2*tsteps half-steps */

/* ------------------------- one half-step (src -> dst) ---------------- */
half_loop:
    leaq    (%rdx,%r15), %rax
    addq    %r10, %rax                  /* source line (1,1) */
    leaq    (%rcx,%r15), %r14
    addq    %r10, %r14                  /* dest   line (1,1) */

    leaq    -1(%rsi), %r9               /* n-2 i iterations */
i_loop:
    movq    %rax, %rbx
    subq    %r15, %rbx                  /* source line (i-1,j) */
    movq    %rax, %rbp
    addq    %r15, %rbp                  /* source line (i+1,j) */
    movq    %rax, %r12
    subq    %r10, %r12                  /* source line (i,j-1) */
    movq    %rax, %r13
    addq    %r10, %r13                  /* source line (i,j+1) */

    leaq    -1(%rsi), %r8               /* n-2 j iterations */
j_loop:
    movl    $5, %r11d                   /* block ends up covering k = 1..4 */

/* ---- vector body:  k = r11-4 .. r11-1 ------------------------------- */
vector_loop:
    cmpq    %rsi, %r11                  /* need r11-1 <= n-2  <=>  r11 <= n-1 */
    ja      vector_done

    vmovupd -32(%rax,%r11,8), %ymm0     /* c                       */
    vaddpd  %ymm0, %ymm0, %ymm3         /* 2*c                     */

    vmovupd -32(%rbp,%r11,8), %ymm1     /* c[i+1]                  */
    vsubpd  %ymm3, %ymm1, %ymm1
    vmovupd -32(%rbx,%r11,8), %ymm2     /* c[i-1]                  */
    vaddpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1        /* 0.125 * di              */

    vmovupd -32(%r13,%r11,8), %ymm2     /* c[j+1]                  */
    vsubpd  %ymm3, %ymm2, %ymm2
    vmovupd -32(%r12,%r11,8), %ymm4     /* c[j-1]                  */
    vaddpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm2, %ymm2        /* 0.125 * dj              */

    vmovupd -24(%rax,%r11,8), %ymm4     /* c[k+1 .. k+4]           */
    vsubpd  %ymm3, %ymm4, %ymm4
    vmovupd -40(%rax,%r11,8), %ymm5     /* c[k-1 .. k+2]           */
    vaddpd  %ymm5, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4        /* 0.125 * dk              */

    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd %ymm0, -32(%r14,%r11,8)

    addq    $4, %r11
    jmp     vector_loop

vector_done:
    subq    $4, %r11                    /* first k not covered by the vector part */

/* ---- scalar tail: k = r11 ------------------------------------------ */
scalar_loop:
    cmpq    %rsi, %r11                  /* process k <= n-2 */
    jae     line_done

    vmovsd  (%rax,%r11,8), %xmm0        /* c                       */
    vaddsd  %xmm0, %xmm0, %xmm3         /* 2*c                     */

    vmovsd  (%rbp,%r11,8), %xmm1        /* c[i+1]                  */
    vsubsd  %xmm3, %xmm1, %xmm1
    vmovsd  (%rbx,%r11,8), %xmm2        /* c[i-1]                  */
    vaddsd  %xmm2, %xmm1, %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1        /* 0.125 * di              */

    vmovsd  (%r13,%r11,8), %xmm2        /* c[j+1]                  */
    vsubsd  %xmm3, %xmm2, %xmm2
    vmovsd  (%r12,%r11,8), %xmm4        /* c[j-1]                  */
    vaddsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm15, %xmm2, %xmm2        /* 0.125 * dj              */

    vmovsd  8(%rax,%r11,8), %xmm4       /* c[k+1]                  */
    vsubsd  %xmm3, %xmm4, %xmm4
    vmovsd  -8(%rax,%r11,8), %xmm5      /* c[k-1]                  */
    vaddsd  %xmm5, %xmm4, %xmm4
    vmulsd  %xmm15, %xmm4, %xmm4        /* 0.125 * dk              */

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0

    vmovsd  %xmm0, (%r14,%r11,8)

    incq    %r11
    jmp     scalar_loop

/* ---- next (i,j) line: all six pointers advance by one line ---------- */
line_done:
    addq    %r10, %rax
    addq    %r10, %rbx
    addq    %r10, %rbp
    addq    %r10, %r12
    addq    %r10, %r13
    addq    %r10, %r14
    decq    %r8
    jnz     j_loop

/* ---- next plane: from source line (i,n-1) to line (i+1,1) ---------- */
    addq    %r10, %rax
    addq    %r10, %rax
    addq    %r10, %r14
    addq    %r10, %r14
    decq    %r9
    jnz     i_loop

/* ---- swap source and destination, next half-step -------------------- */
    movq    %rdx, %r11
    movq    %rcx, %rdx
    movq    %r11, %rcx
    decq    %rdi
    jnz     half_loop

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size   heat3d, .-heat3d

    .section .rodata
    .align  8
.LC0:
    .double 0.125
