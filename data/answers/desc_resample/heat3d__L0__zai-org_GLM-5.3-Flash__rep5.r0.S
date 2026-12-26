/*
 * void heat3d(long tsteps, long n, double *A, double *B)
 *
 * GNU as, AT&T syntax, x86-64 System V.
 *
 * Element (i,j,k) of X is at X[(i*n + j)*n + k].  Only interior
 * elements (1 <= i,j,k <= n-2) are written.
 *
 * One timestep:
 *   B = stencil7(A);  A = stencil7(B);
 * Both passes share the code at .Lstep (source in %r10, dest in %r11).
 *
 * FP evaluation order follows the C reference expression exactly
 * (multiplications by 2.0 and 0.125 are exact powers of two, and the
 * three 0.125*(x - 2c + y) terms are summed left to right, then + c),
 * so results are bitwise identical to the scalar C code.
 *
 * The k dimension is vectorized with AVX (4 doubles per lane group).
 * Full 4-element vectors run while k+3 <= n-2; the remaining k values
 * (at most 3) are handled by a scalar loop, so no boundary element is
 * ever written and no out-of-bounds access occurs.  A scalar-only
 * (SSE2) fallback is selected at runtime when AVX is unavailable.
 */
    .text
    .globl heat3d
    .type  heat3d, @function

heat3d:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rsi, %r12                  /* n                          */
    mov  %rdx, %r14                  /* A                          */
    mov  %rcx, %r15                  /* B                          */

    /* Runtime check: AVX (CPUID.1:ECX bit 28), OSXSAVE (bit 27)
       and OS YMM state enabled (XCR0 bits 2:1).                     */
    mov  $1, %eax
    cpuid
    and  $0x18000000, %ecx
    cmp  $0x18000000, %ecx
    jne  .Lnoavx
    xor  %ecx, %ecx
    xgetbv
    and  $0x6, %eax
    cmp  $0x6, %eax
    jne  .Lnoavx

    vmovddup .Lc125(%rip), %ymm10    /* broadcast 0.125            */
    vmovddup .Lctwo(%rip), %ymm11    /* broadcast 2.0              */
    mov  $5, %r13d                   /* vector-phase k offset      */
    jmp  .Lmode_ok

.Lnoavx:
    movsd .Lc125(%rip), %xmm10       /* scalar 0.125               */
    movsd .Lctwo(%rip), %xmm11       /* scalar 2.0                 */
    mov  $0x100000, %r13d            /* huge offset: vector loop
                                        never taken (signed cmp)   */

.Lmode_ok:
    mov  %rdi, %rbx                  /* tsteps                     */
    test %rbx, %rbx
    jle  .Ldone

.Ltimestep:
    /* pass 1: B <- stencil(A) */
    mov  %r14, %r10                  /* S = A                      */
    mov  %r15, %r11                  /* D = B                      */
    mov  %r12, %rsi                  /* n                          */
    mov  %r13, %rdx                  /* vector-phase k offset      */
    call .Lstep
    /* pass 2: A <- stencil(B) */
    mov  %r15, %r10                  /* S = B                      */
    mov  %r14, %r11                  /* D = A                      */
    mov  %r12, %rsi
    mov  %r13, %rdx
    call .Lstep

    dec  %rbx
    jnz  .Ltimestep

.Ldone:
    cmp  $5, %r13d
    jne  .Lpopregs
    vzeroupper
.Lpopregs:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

/*
 * .Lstep: one full pass of the 7-point stencil.
 *   %r10 = source array, %r11 = destination array,
 *   %rsi = n, %rdx = vector-phase k offset (5 if AVX, huge otherwise).
 *   Preserves all callee-saved registers.
 *
 *   For 1 <= i,j,k <= n-2:
 *     D[i,j,k] = 0.125*(S[i+1,j,k] - 2*S[i,j,k] + S[i-1,j,k])
 *              + 0.125*(S[i,j+1,k] - 2*S[i,j,k] + S[i,j-1,k])
 *              + 0.125*(S[i,j,k+1] - 2*S[i,j,k] + S[i,j,k-1])
 *              + S[i,j,k];
 */
.Lstep:
    push %rbx
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov  %rsi, %r13                  /* n                          */
    mov  %rdx, %r9                   /* vector-phase k offset      */
    mov  %r13, %rdi
    imul %r13, %rdi                  /* nn = n*n                   */
    lea  -2(%r13), %rax              /* i limit = n-2              */
    mov  $1, %ebx                    /* i = 1                      */

.Li_loop:
    cmp  %rax, %rbx
    jg   .Li_done
    mov  $1, %r8d                    /* j = 1                      */
    mov  %rax, %rsi                  /* j limit = n-2 (rax = n-2)  */

.Lj_loop:
    cmp  %rsi, %r8
    jg   .Lj_done

    /* vector-phase k limit is n - vecoff ( = n-5 with AVX ) */
    mov  %r13, %rsi
    sub  %r9, %rsi

    /* compute row base pointers */
    mov  %rbx, %rax
    imul %rdi, %rax                  /* i*nn                       */
    mov  %r8, %rdx
    imul %r13, %rdx                  /* j*n                        */
    add  %rdx, %rax                  /* offset of row (i,j)        */

    mov  %r10, %r14
    add  %rax, %r14                  /* r14 = &S[i][j][0]          */
    lea  (%r14,%r13), %r15           /* r15 = &S[i][j+1][0]        */
    mov  %r14, %rbp
    sub  %r13, %rbp                  /* rbp = &S[i][j-1][0]        */
    mov  %r14, %rdx
    add  %rdi, %rdx                  /* rdx = &S[i+1][j][0]        */
    mov  %r14, %rcx
    sub  %rdi, %rcx                  /* rcx = &S[i-1][j][0]        */
    add  %r11, %rax                  /* rax = &D[i][j][0]          */

    mov  $1, %r12d                   /* k = 1                      */

.Lkv_loop:                           /* vectorized k loop          */
    cmp  %rsi, %r12
    jg   .Lkv_end

    vmovupd (%r14,%r12), %ymm0       /* S[i,j,k   .. k+3]          */
    vmovupd 8(%r14,%r12), %ymm1      /* S[i,j,k+1 .. k+4]          */
    vmovupd -8(%r14,%r12), %ymm2     /* S[i,j,k-1 .. k+2]          */
    vmovupd (%r15,%r12), %ymm3       /* S[i,j+1,k .. ]             */
    vmovupd (%rbp,%r12), %ymm4       /* S[i,j-1,k .. ]             */
    vmovupd (%rdx,%r12), %ymm5       /* S[i+1,j,k .. ]             */
    vmovupd (%rcx,%r12), %ymm6       /* S[i-1,j,k .. ]             */

    vmulpd %ymm11, %ymm0, %ymm9      /* 2*C                        */
    vsubpd %ymm9, %ymm5, %ymm7       /* S[i+1] - 2C                */
    vaddpd %ymm6, %ymm7, %ymm7       /*        + S[i-1]            */
    vmulpd %ymm10, %ymm7, %ymm7      /* T1 = 0.125*(...)           */
    vmovapd %ymm7, %ymm8
    vsubpd %ymm9, %ymm3, %ymm7       /* S[j+1] - 2C                */
    vaddpd %ymm4, %ymm7, %ymm7
    vmulpd %ymm10, %ymm7, %ymm7      /* T2 = 0.125*(...)           */
    vaddpd %ymm7, %ymm8, %ymm8       /* T1 + T2                    */
    vsubpd %ymm9, %ymm1, %ymm7       /* S[k+1] - 2C                */
    vaddpd %ymm2, %ymm7, %ymm7
    vmulpd %ymm10, %ymm7, %ymm7      /* T3 = 0.125*(...)           */
    vaddpd %ymm7, %ymm8, %ymm8       /* + T3                       */
    vaddpd %ymm0, %ymm8, %ymm8       /* + C                        */
    vmovupd %ymm8, (%rax,%r12)

    add  $4, %r12
    jmp  .Lkv_loop

.Lkv_end:
    lea  -2(%r13), %rsi              /* scalar-phase k limit = n-2 */
    cmp  $5, %r9d                    /* AVX available?             */
    je   .Lks_avx

.Lks_sse:                            /* scalar k loop (SSE2)       */
    cmp  %rsi, %r12
    jg   .Lk_done
    movsd (%r14,%r12), %xmm0         /* C                          */
    movsd %xmm0, %xmm2
    addsd %xmm2, %xmm2               /* 2C                         */
    movsd (%rdx,%r12), %xmm1         /* S[i+1]                     */
    subsd %xmm2, %xmm1
    addsd (%rcx,%r12), %xmm1         /* + S[i-1]                   */
    mulsd %xmm10, %xmm1              /* T1 = 0.125*(...)           */
    movsd (%r15,%r12), %xmm3         /* S[j+1]                     */
    subsd %xmm2, %xmm3
    addsd (%rbp,%r12), %xmm3         /* + S[j-1]                   */
    mulsd %xmm10, %xmm3              /* T2 = 0.125*(...)           */
    addsd %xmm3, %xmm1               /* T1 + T2                    */
    movsd 8(%r14,%r12), %xmm4        /* S[k+1]                     */
    subsd %xmm2, %xmm4
    addsd -8(%r14,%r12), %xmm4       /* + S[k-1]                   */
    mulsd %xmm10, %xmm4              /* T3 = 0.125*(...)           */
    addsd %xmm4, %xmm1               /* + T3                       */
    addsd %xmm0, %xmm1               /* + C                        */
    movsd %xmm1, (%rax,%r12)
    inc  %r12
    jmp  .Lks_sse

.Lks_avx:                            /* scalar k loop (AVX)        */
    cmp  %rsi, %r12
    jg   .Lk_done
    vmovsd (%r14,%r12), %xmm0        /* C                          */
    vmulsd %xmm11, %xmm0, %xmm2      /* 2C                         */
    vmovsd (%rdx,%r12), %xmm1        /* S[i+1]                     */
    vsubsd %xmm2, %xmm1, %xmm1
    vaddsd (%rcx,%r12), %xmm1, %xmm1
    vmulsd %xmm10, %xmm1, %xmm1      /* T1 = 0.125*(...)           */
    vmovsd (%r15,%r12), %xmm3        /* S[j+1]                     */
    vsubsd %xmm2, %xmm3, %xmm3
    vaddsd (%rbp,%r12), %xmm3, %xmm3
    vmulsd %xmm10, %xmm3, %xmm3      /* T2 = 0.125*(...)           */
    vaddsd %xmm3, %xmm1, %xmm1       /* T1 + T2                    */
    vmovsd 8(%r14,%r12), %xmm4       /* S[k+1]                     */
    vsubsd %xmm2, %xmm4, %xmm4
    vaddsd -8(%r14,%r12), %xmm4, %xmm4
    vmulsd %xmm10, %xmm4, %xmm4      /* T3 = 0.125*(...)           */
    vaddsd %xmm4, %xmm1, %xmm1       /* + T3                       */
    vaddsd %xmm0, %xmm1, %xmm1       /* + C                        */
    vmovsd %xmm1, (%rax,%r12)
    inc  %r12
    jmp  .Lks_avx

.Lk_done:
    inc  %r8                         /* next j                     */
    jmp  .Lj_loop

.Lj_done:
    lea  -2(%r13), %rax              /* rebuild i limit            */
    inc  %rbx                        /* next i                     */
    jmp  .Li_loop

.Li_done:
    pop  %r15
    pop  %r14
    pop  %r13
    pop  %r12
    pop  %rbp
    pop  %rbx
    ret

    .section .rodata
    .align 8
.Lc125:
    .double 0.125
.Lctwo:
    .double 2.0

    .size heat3d, .-heat3d
    .section .note.GNU-stack,"",@progbits
