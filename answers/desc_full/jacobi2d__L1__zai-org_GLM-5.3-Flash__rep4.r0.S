/* jacobi2d - 5-point Jacobi stencil, two half-steps per time iteration.
   void jacobi2d(long tsteps, long n, double *A, double *B)
   A, B are n x n row-major matrices, A != B, n >= 3, tsteps >= 1.
*/
    .text

/* Macro: one half-step.
   %1 = source matrix base register, %2 = destination matrix base register,
   %3 = local label prefix (must be unique per expansion).
   Register use:
     r12 = n           r13 = A base      r14 = B base   r15 = tsteps counter
     r10 = row stride in bytes (8*n)
     r9  = row i-1 of source    r11 = row i of source   r8 = row i+1 of source
     rbp = row i of destination
     rcx = column index j      rsi = n-2 (last interior column)
     rax, rdx, rdi = address scratch
     ymm5 = 0.2 broadcast, xmm6 = 0.2 scalar
*/
.macro STENCIL srcreg, dstreg, L
    lea  r9,  [\srcreg + r10]        /* source row i-1 (i = 1)        */
    lea  r11, [\srcreg + 2*r10]      /* source row i                  */
    lea  r8,  [\srcreg + 3*r10]      /* source row i+1                */
    lea  rbp, [\dstreg + 2*r10]      /* destination row i             */
    mov  ebx, 1                      /* i = 1                         */
\L\()row:
    mov  rsi, r12
    sub  rsi, 2                      /* rsi = n-2 = last interior col */
    mov  ecx, 1                      /* j = 1                         */
\L\()vec:
    lea  rax, [rcx+3]
    cmp  rax, rsi
    ja   \L\()tail
    /* vector block: j, j+1, j+2, j+3 */
    lea  rax, [r11 + rcx*8]          /* &src[i][j]   */
    lea  rdx, [r9  + rcx*8]          /* &src[i-1][j] */
    lea  rdi, [r8  + rcx*8]          /* &src[i+1][j] */
    vmovupd ymm0, [rax]
    vmovupd ymm1, [rax-8]            /* left neighbours  */
    vmovupd ymm2, [rax+8]            /* right neighbours */
    vmovupd ymm3, [rdx]
    vmovupd ymm4, [rdi]
    vaddpd  ymm0, ymm0, ymm1
    vaddpd  ymm0, ymm0, ymm2
    vaddpd  ymm0, ymm0, ymm3
    vaddpd  ymm0, ymm0, ymm4
    vmulpd  ymm0, ymm0, ymm5
    vmovupd [rbp + rcx*8], ymm0
    add  rcx, 4
    jmp  \L\()vec
\L\()tail:
    cmp  rcx, rsi
    ja   \L\()rowdone
    /* scalar remainder */
    vmovsd xmm1, [r11 + rcx*8 - 8]   /* src[i][j-1] */
    vmovsd xmm2, [r11 + rcx*8 + 8]   /* src[i][j+1] */
    vmovsd xmm3, [r9  + rcx*8]       /* src[i-1][j] */
    vmovsd xmm4, [r8  + rcx*8]       /* src[i+1][j] */
    vmovsd xmm0, [r11 + rcx*8]       /* src[i][j]   */
    vaddsd xmm0, xmm0, xmm1
    vaddsd xmm0, xmm0, xmm2
    vaddsd xmm0, xmm0, xmm3
    vaddsd xmm0, xmm0, xmm4
    vmulsd xmm0, xmm0, xmm6
    vmovsd [rbp + rcx*8], xmm0
    inc  rcx
    jmp  \L\()tail
\L\()rowdone:
    add  r9,  r10
    add  r11, r10
    add  r8,  r10
    add  rbp, r10
    inc  rbx
    lea  rax, [r12-1]                /* n-1 */
    cmp  rbx, rax                    /* i < n-1 ? */
    jb   \L\()row
.endm

    .globl  jacobi2d
    .type   jacobi2d, @function
    .align  16
jacobi2d:
    push   rbx
    push   rbp
    push   r12
    push   r13
    push   r14
    push   r15

    mov    r15, rdi                  /* tsteps */
    mov    r12, rsi                  /* n      */
    mov    r13, rdx                  /* A      */
    mov    r14, rcx                  /* B      */
    lea    r10, [r12*8]              /* 8*n bytes per row */

    vmovapd ymm5, [rip+.Lconst02]    /* {0.2, 0.2, 0.2, 0.2} */
    vmovsd  xmm6, [rip+.Lconst02]    /* 0.2 scalar */

.Ltime_loop:
    /* B[i][j] = 0.2 * (A[i][j] + A[i][j-1] + A[i][j+1] + A[i-1][j] + A[i+1][j]) */
    STENCIL r13, r14, .Lp1

    /* A[i][j] = 0.2 * (B[i][j] + B[i][j-1] + B[i][j+1] + B[i-1][j] + B[i+1][j]) */
    STENCIL r14, r13, .Lp2

    dec    r15
    jnz    .Ltime_loop

    vzeroupper
    pop    r15
    pop    r14
    pop    r13
    pop    r12
    pop    rbp
    pop    rbx
    ret

    .section .rodata
    .align 32
.Lconst02:
    .double 0.2, 0.2, 0.2, 0.2

    .size jacobi2d, .-jacobi2d
